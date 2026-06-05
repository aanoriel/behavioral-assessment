clc; clear; close all;

%% ========== 输入 SEQ ==========
seqNm = {'D:\LRS_meilab_data\260514\LRS0009\Saline\Open Field Test\SertGi_OFT_lrs0009.seq'}; % tracking video (SEQ)
fps = 24.9456;

binSec = 10;                 
binFrames = max(1, round(binSec * fps));

jumpThrPx = 80;    % 跳变阈值（像素）：超过这个认为是“瞬移/丢点”,不计入距离
                    % 可调：50/80/120... 设为 inf 表示不剔除


bw    = cell(size(seqNm));
bnds  = cell(size(seqNm));
types = cell(size(seqNm));
Perm  = struct([]);
numFrames = zeros(size(seqNm));
Y_smooth  = cell(size(seqNm));

%% ========== 读取帧数 ==========
for i = 1:length(seqNm)
    seqFile = seqNm{i};
    info = seqIo(seqFile, 'getInfo');
    numFrames(i) = info.numFrames;
    fprintf('文件 %s 包含 %d 帧。\n', seqFile, numFrames(i));
end

%% ========== 选择 ROI（检测/笼区区域）并设置 tracking 参数 ==========
for i = 1:length(seqNm)
    info = seqIo(seqNm{i}, 'getinfo');
    n = info.numFrames;

    sr = seqIo(seqNm{i}, 'reader');
    sr.seek(1);
    I = sr.getframe();

    figure; imshow(I); title(sprintf('select the detection/cage area (seq %d)', i));
    bw{i} = roipoly;

    bnds{i}  = [0 n];
    types{i} = {'R'};

    Perm(i).resize    = 0;
    Perm(i).mask      = bw{i};
    Perm(i).ILcorrect = 1;
end

%% ========== 运行 tracker，并做平滑 ==========
for i = 1:length(seqNm)
    tic;
    mouseTrackerRun(seqNm{i}, bnds{i}, types{i}, Perm(i));
    toc

    trkNm_T = regexprep(seqNm{i}, '.seq', '-track.mat');
    S = load(trkNm_T, 'Y');
    Y = S.Y;

    Pos = nan(length(Y), 2);
    for m = 1:length(Y)
        Pos(m,:) = Y{1,1,m}(1,:);
    end

    PosT = nan(size(Pos));
    PosT(:,1) = smooth(Pos(:,1), 15);
    PosT(:,2) = smooth(Pos(:,2), 15);

    for m = 1:length(Y)
        Y{1,1,m} = PosT(m,:);
    end

    trkNm_T_smooth = regexprep(trkNm_T, '-track.mat', '-track_smooth.mat');
    save(trkNm_T_smooth, 'Y');

    Y_smooth{i} = Y;
end

%% ========== 选择顶点 polygon 并保存 ==========
% 默认用第一个 seq 的第一帧
sr = seqIo(seqNm{1}, 'reader');
sr.seek(1);
I = sr.getframe();

figure; imshow(I); title('select the vertex (polygon)');
ROI = drawpolygon;
polygon = ROI.Position;
save('roi_polygon.mat', 'polygon');

exportgraphics(gcf, 'RTCPP.tif', 'Resolution', 300);

%% ========== 提取设定帧段的数据 ==========
% 默认分析第一个 seq
Y = Y_smooth{1};
YY = squeeze(Y);
nF = numFrames(1);

% 限制范围不超过视频长度
startFrame = 1;
endFrame   = nF;

if startFrame >= endFrame
    error('分析帧范围不合法或超出视频长度');
end

fprintf('\n===== Analysis window =====\n');
fprintf('Frame window: %d - %d\n', startFrame, endFrame);
fprintf('Time window: %.2f - %.2f s\n', startFrame / fps, endFrame / fps);
fprintf('Time window: %.2f - %.2f min\n', startFrame / fps / 60, endFrame / fps / 60);

nSel = endFrame - startFrame + 1;
xloc = nan(nSel, 1);
yloc = nan(nSel, 1);

for k = 1:nSel
    n = startFrame + k - 1;
    data = YY{n,1};
    xloc(k) = data(1);
    yloc(k) = -data(2);
end

% 有效点 mask
ok = isfinite(xloc) & isfinite(yloc);

%% ========== overlay routes and polygon ==========
figure;
plot(xloc(ok), yloc(ok), 'r-');
xlim([80 550]); 
ylim([-450 -30]);
title(sprintf('Route (frames %d-%d)', startFrame, endFrame));
saveas(gcf, sprintf('line_%dto%d.tif', startFrame, endFrame));

%% ========== plot heatmap ==========
figure;
heatmapp(xloc(ok), yloc(ok), 'nbins', [100 200], 'lim', {[80 550] [-450 -30]});
colorbar;
set(gca, 'CLim', [0 30]);
title(sprintf('Heatmap (frames %d-%d)', startFrame, endFrame));
saveas(gcf, sprintf('heatmap_%dto%d.tif', startFrame, endFrame));

%% ========== 运动长度 + 分箱速度 ==========
x = xloc(:);
y = yloc(:);

ok = isfinite(x) & isfinite(y);

dx = diff(x);
dy = diff(y);
validStep = ok(1:end-1) & ok(2:end);   % 相邻两帧都有效才算

stepDist = nan(size(dx));
stepDist(validStep) = hypot(dx(validStep), dy(validStep));   % 每一步距离(px)

% 跳变剔除
jumpMask = stepDist > jumpThrPx;
stepDist(jumpMask) = NaN;

% 总路程（px）
totalDist_px = nansum(stepDist);

fprintf('\n===== Locomotion distance =====\n');
fprintf('Total distance: %.2f px\n', totalDist_px);
fprintf('Valid steps: %d / %d, Removed jumps: %d (thr=%.1f px)\n', ...
    nnz(validStep), numel(stepDist), nnz(jumpMask & validStep), jumpThrPx);

% 分箱速度（px/s）
nSteps = numel(stepDist);
nBins  = ceil(nSteps / binFrames);

distPerBin_px = zeros(nBins,1);
for b = 1:nBins
    a = (b-1) * binFrames + 1;
    c = min(b * binFrames, nSteps);
    distPerBin_px(b) = nansum(stepDist(a:c));
end
speedPerBin_px_s = distPerBin_px / binSec;

% 这里时间坐标用“原视频绝对时间”
Start_s = (startFrame / fps) + (0:nBins-1)' * binSec;
End_s   = (startFrame / fps) + (1:nBins)'   * binSec;
binIdx  = (1:nBins)';

speedTbl = table(binIdx, Start_s, End_s, distPerBin_px, speedPerBin_px_s, ...
    'VariableNames', {'Bin','Start_s','End_s','Distance_px','Speed_px_per_s'});

csvName = sprintf('speed_binned_%dto%dframes.csv', startFrame, endFrame);
writetable(speedTbl, csvName);

% 画速度曲线
figure;
tPoint = Start_s + binSec/2;
plot(tPoint, speedPerBin_px_s, '-', 'LineWidth', 1.2, 'MarkerSize', 3);
xlabel('Time (s)');
ylabel('Speed (px/s)');
title(sprintf('Speed (bin=%.1fs) | Total distance = %.1f px', binSec, totalDist_px));
saveas(gcf, sprintf('speed_binned_%dto%dframes.tif', startFrame, endFrame));

%% ========== 定义 inside 区域 ==========
inside_x = [polygon(1,1); polygon(2,1); polygon(3,1); polygon(4,1)];
inside_y = -[polygon(1,2); polygon(2,2); polygon(3,2); polygon(4,2)];
polyin_inside = polyshape({inside_x}, {inside_y});

% 判断每一帧是否在 inside 区域（对 NaN 点默认 false）
TFin_inside = false(size(xloc));
TFin_inside(ok) = isinterior(polyin_inside, xloc(ok), yloc(ok));

inside_segments  = get_time_segments(TFin_inside);
outside_segments = get_outside_segments(inside_segments, nSel);

%% ========== 统计 inside / outside 占比 + 时间 ==========
validFrames = ok;

inside_count  = sum(TFin_inside(validFrames));
outside_count = sum(~TFin_inside(validFrames));

total_count = inside_count + outside_count;

inside_pct  = inside_count  / total_count * 100;
outside_pct = outside_count / total_count * 100;

inside_time_s  = inside_count  / fps;
outside_time_s = outside_count / fps;

fprintf('\n===== Inside / Outside Occupancy =====\n');
fprintf('Inside : %d frames (%.2f%%, %.2f s)\n', inside_count, inside_pct, inside_time_s);
fprintf('Outside: %d frames (%.2f%%, %.2f s)\n', outside_count, outside_pct, outside_time_s);

% 另外保存一个 txt 结果
fid = fopen(sprintf('inside_outside_summary_%dto%dframes.txt', startFrame, endFrame), 'w');
fprintf(fid, 'Analysis frame range: %d - %d\n', startFrame, endFrame);
fprintf(fid, 'Analysis time range : %.2f - %.2f s\n\n', startFrame/fps, endFrame/fps);

fprintf(fid, 'Inside frames : %d\n', inside_count);
fprintf(fid, 'Outside frames: %d\n', outside_count);
fprintf(fid, 'Inside percent : %.2f%%\n', inside_pct);
fprintf(fid, 'Outside percent: %.2f%%\n', outside_pct);
fprintf(fid, 'Inside time (s) : %.2f\n', inside_time_s);
fprintf(fid, 'Outside time (s): %.2f\n', outside_time_s);
fclose(fid);

%% ========== 画饼图 ==========
pieLabels = {sprintf('Inside\n%.2f%%\n%.2fs', inside_pct, inside_time_s), ...
             sprintf('Outside\n%.2f%%\n%.2fs', outside_pct, outside_time_s)};

figure;
set(gcf, 'Position', [200 200 600 600]);

p = pie([inside_count, outside_count], [], pieLabels);

colormap([0 0 1; 1 0 0]);

txt = findobj(p, 'Type', 'text');
set(txt, 'FontSize', 10, 'FontWeight', 'bold');

for i = 1:length(txt)
    pos = get(txt(i), 'Position');
    txt(i).Position = pos * 1;
end

exportgraphics(gcf, sprintf('inside_outside_pie_%dto%dframes.tif', startFrame, endFrame), 'Resolution', 300);

%% ========== 输出时间段 ==========
% 转回原视频真实帧号
inside_segments_abs  = inside_segments  + (startFrame - 1);
outside_segments_abs = outside_segments + (startFrame - 1);

outputFileName = sprintf('open_field_time_%dto%dframes.txt', startFrame, endFrame);
write_segments_txt(outputFileName, inside_segments_abs, outside_segments_abs);
disp(['时间段已保存到 ', outputFileName]);
close all;
%% ===================== 本地函数 =====================

function write_segments_txt(fname, inside_segments, outside_segments)
    inside_cell  = num2cell(inside_segments);
    outside_cell = num2cell(outside_segments);

    inside_with_type  = [inside_cell,  repmat({'Inside'},  size(inside_segments,1),  1)];
    outside_with_type = [outside_cell, repmat({'Outside'}, size(outside_segments,1), 1)];

    all_segments = [inside_with_type; outside_with_type];
    all_segments = sortrows(all_segments, 1);

    fid = fopen(fname, 'w');
    if fid == -1
        error('无法打开文件 %s', fname);
    end

    fprintf(fid, 'Time Segments\n\n');
    fprintf(fid, 'Configuration file:\nInside i\nOutside o\n\n');
    fprintf(fid, 'S1:start end type\n\n');

    for iSeg = 1:size(all_segments, 1)
        fprintf(fid, '%d %d %s\n', all_segments{iSeg, 1}, all_segments{iSeg, 2}, all_segments{iSeg, 3});
    end
    fclose(fid);
end

function segments = get_time_segments(region_data)
    if ~islogical(region_data)
        error('Input region_data must be a logical array.');
    end
    if ~any(region_data)
        segments = [];
        return;
    end

    indices = find(region_data);
    diff_indices = diff(indices);
    breaks = [0; find(diff_indices > 1); numel(indices)];

    start_points = indices(breaks(1:end-1) + 1);
    end_points   = indices(breaks(2:end));

    valid = start_points <= end_points;
    start_points = start_points(valid);
    end_points   = end_points(valid);

    segments = [start_points, end_points];
end

function outside_segments = get_outside_segments(inside_segments, numFrames)
    if isempty(inside_segments)
        outside_segments = [1, numFrames];
        return;
    end

    outside_segments = [];
    start_frame = 1;

    for i = 1:size(inside_segments, 1)
        inside_start = inside_segments(i, 1);
        inside_end   = inside_segments(i, 2);

        if start_frame < inside_start
            outside_segments = [outside_segments; start_frame, inside_start - 1]; %#ok<AGROW>
        end
        start_frame = inside_end + 1;
    end

    if start_frame <= numFrames
        outside_segments = [outside_segments; start_frame, numFrames];
    end
end