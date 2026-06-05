%% elevated plus maze behavior analysis
clc; clear;

folder = "D:\LRS_meilab_data\260514\LRS0009\Saline\Elevated Plus Maze"; % 输入文件路径，例如 "D:\data\mouse01"

[Fstart, Fstop, behaviors] = inputtext(fullfile(folder,"SertGi_EPM_lrs0009.txt")); % 输入注释文件

intro_id = strfind_part(behaviors, {'introduce'});
rmv_id = strfind_part(behaviors, {'remove'});

% 如果找到多个 introduce/remove，只取第一个
intro_id = intro_id(1);
rmv_id = rmv_id(1);

SFstart = Fstart(intro_id:rmv_id-1);
SFstop = Fstop(intro_id:rmv_id-1);
Sbehaviors = behaviors(intro_id:rmv_id-1);

fps = 25;

analysis_duration = 300;


%% ===================== 1. 绘制 closed/open arm 时间轴图 =====================

fig = figure(1);
clf;
hold on;

% closed arm
closedid = strfind_part(Sbehaviors, {'closed_arm'});
hline1 = line(NaN, NaN, ...
    'LineWidth', 5, ...
    'LineStyle', '-', ...
    'Color', 'r');

for i = 1:length(closedid)
    rectangle('Position', ...
        [(SFstart(closedid(i)) - Fstop(intro_id)) / fps, ...
        0, ...
        (SFstop(closedid(i)) - SFstart(closedid(i))) / fps, ...
        0.2], ...
        'FaceColor', 'r', ...
        'EdgeColor', 'none');
end

% open arm
openid = strfind_part(Sbehaviors, {'open_arm'});
hline2 = line(NaN, NaN, ...
    'LineWidth', 5, ...
    'LineStyle', '-', ...
    'Color', 'y');

for i = 1:length(openid)
    rectangle('Position', ...
        [(SFstart(openid(i)) - Fstop(intro_id)) / fps, ...
        0, ...
        (SFstop(openid(i)) - SFstart(openid(i))) / fps, ...
        0.2], ...
        'FaceColor', 'y', ...
        'EdgeColor', 'none');
end

lgd = legend([hline1, hline2], {'closed\_arm', 'open\_arm'});
set(lgd, 'Position', [0.943, 0.739, 0, 0]);

set(gcf, 'Units', 'Normalized', 'OuterPosition', [0.1, 0.5, 0.8, 0.2]);

set(gca, 'ytick', []);
box on;

ylabel('');
xlabel('Time / s');

xlim([0 analysis_duration]);

saveas(fig, fullfile(folder, 'epm_timeline.fig'));
saveas(fig, fullfile(folder, 'epm_timeline.png'));


%% ===================== 2. 计算 closed/open arm 停留时间 =====================

closed_arm_time = sum((SFstop(closedid) - SFstart(closedid)) / fps);
open_arm_time = sum((SFstop(openid) - SFstart(openid)) / fps);

% center 或未标注时间
center_or_other_time = max(analysis_duration - closed_arm_time - open_arm_time, 0);

total_time = closed_arm_time + open_arm_time + center_or_other_time;

closed_arm_percent = closed_arm_time / total_time * 100;
open_arm_percent = open_arm_time / total_time * 100;
center_or_other_percent = center_or_other_time / total_time * 100;


%% ===================== 3. 计算 open arm entries 和首次进入 open arm 潜伏期 =====================

% zone: 1 = closed_arm, 2 = open_arm, 0 = center/other
zone = zeros(length(Sbehaviors), 1);
zone(closedid) = 1;
zone(openid) = 2;

% 只保留 closed/open arm 的行为片段
valid_idx = find(zone > 0);
valid_zone = zone(valid_idx);
valid_start = SFstart(valid_idx);

% 高架十字迷宫通常从 center 开始，因此初始状态设为 0
% 如果你明确是从 closed_arm 开始，也可以改成 current_zone = 1
current_zone = 0;

open_arm_entry_count = 0;
first_open_arm_latency = NaN;

for k = 1:length(valid_zone)

    % 只有从非 open_arm 进入 open_arm 时，才算一次 open arm entry
    if valid_zone(k) == 2 && current_zone ~= 2

        open_arm_entry_count = open_arm_entry_count + 1;

        % 第一次进入 open arm 的潜伏期
        if isnan(first_open_arm_latency)
            first_open_arm_latency = (valid_start(k) - Fstop(intro_id)) / fps;
        end
    end

    current_zone = valid_zone(k);
end


%% ===================== 4. 在命令行输出结果 =====================

fprintf('\n===== Elevated Plus Maze Analysis Result =====\n');

fprintf('Closed arm time: %.2f s, %.2f%%\n', closed_arm_time, closed_arm_percent);
fprintf('Open arm time: %.2f s, %.2f%%\n', open_arm_time, open_arm_percent);
fprintf('Center/other time: %.2f s, %.2f%%\n', center_or_other_time, center_or_other_percent);

fprintf('Open arm entries: %d\n', open_arm_entry_count);

if isnan(first_open_arm_latency)
    fprintf('First open arm latency: No open arm entry detected\n');
else
    fprintf('First open arm latency: %.2f s\n', first_open_arm_latency);
end


%% ===================== 5. 绘制时间分布饼图 =====================

fig2 = figure(2);
clf;

time_values = [closed_arm_time, open_arm_time, center_or_other_time];

pie_labels = {
    sprintf('Closed arm\n%.1f s, %.1f%%', closed_arm_time, closed_arm_percent), ...
    sprintf('Open arm\n%.1f s, %.1f%%', open_arm_time, open_arm_percent), ...
    sprintf('Center/Other\n%.1f s, %.1f%%', center_or_other_time, center_or_other_percent)
};

% 如果某一类时间为 0，则不画出来
valid_pie_id = time_values > 0;

pie(time_values(valid_pie_id), pie_labels(valid_pie_id));

% 颜色对应：closed arm = red, open arm = yellow, center/other = gray
colors = [
    1.0 0.0 0.0;
    1.0 1.0 0.0;
    0.7 0.7 0.7
];

colormap(colors(valid_pie_id, :));

if isnan(first_open_arm_latency)
    pie_title = sprintf('EPM time distribution | Open arm entries = %d | No open arm entry', ...
        open_arm_entry_count);
else
    pie_title = sprintf('EPM time distribution | Open arm entries = %d | First open arm latency = %.2f s', ...
        open_arm_entry_count, first_open_arm_latency);
end

title(pie_title);

saveas(fig2, fullfile(folder, 'epm_time_distribution_pie.fig'));
saveas(fig2, fullfile(folder, 'epm_time_distribution_pie.png'));


%% ===================== 6. 导出 Excel 汇总结果 =====================

result_table = table( ...
    closed_arm_time, ...
    open_arm_time, ...
    center_or_other_time, ...
    closed_arm_percent, ...
    open_arm_percent, ...
    center_or_other_percent, ...
    open_arm_entry_count, ...
    first_open_arm_latency, ...
    'VariableNames', { ...
        'ClosedArmTime_s', ...
        'OpenArmTime_s', ...
        'CenterOrOtherTime_s', ...
        'ClosedArmPercent', ...
        'OpenArmPercent', ...
        'CenterOrOtherPercent', ...
        'OpenArmEntries', ...
        'FirstOpenArmLatency_s'} );

writetable(result_table, fullfile(folder, 'epm_summary.xlsx'));