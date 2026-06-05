%% light-dark box behavior analysis
clc; clear;

folder = "D:\LRS_meilab_data\260514\LRS0009\CNO\Light-Dark Box"; % 输入文件路径，例如 "D:\data\mouse01"

[Fstart, Fstop, behaviors] = inputtext(fullfile(folder,"SertGi_LDB_lrs0009.txt")); % 输入注释文件

intro_id = strfind_part(behaviors, {'introduce'});
rmv_id = strfind_part(behaviors, {'remove'});

% 如果找到多个 introduce/remove，只取第一个
intro_id = intro_id(1);
rmv_id = rmv_id(1);

SFstart = Fstart(intro_id:rmv_id-1);
SFstop = Fstop(intro_id:rmv_id-1);
Sbehaviors = behaviors(intro_id:rmv_id-1);

fps = 25;

analysis_duration = 600;


%% ===================== 1. 绘制 light/dark 时间轴图 =====================

fig = figure(1);
clf;
hold on;

% light side
lightid = strfind_part(Sbehaviors, {'light_side'});
hline1 = line(NaN, NaN, ...
    'LineWidth', 5, ...
    'LineStyle', '-', ...
    'Color', 'r');

for i = 1:length(lightid)
    rectangle('Position', ...
        [(SFstart(lightid(i)) - Fstop(intro_id)) / fps, ...
        0, ...
        (SFstop(lightid(i)) - SFstart(lightid(i))) / fps, ...
        0.2], ...
        'FaceColor', 'r', ...
        'EdgeColor', 'none');
end

% dark side
darkid = strfind_part(Sbehaviors, {'dark_side'});
hline2 = line(NaN, NaN, ...
    'LineWidth', 5, ...
    'LineStyle', '-', ...
    'Color', 'y');

for i = 1:length(darkid)
    rectangle('Position', ...
        [(SFstart(darkid(i)) - Fstop(intro_id)) / fps, ...
        0, ...
        (SFstop(darkid(i)) - SFstart(darkid(i))) / fps, ...
        0.2], ...
        'FaceColor', 'y', ...
        'EdgeColor', 'none');
end

legend([hline1, hline2], {'light\_side', 'dark\_side'});
rect = [0.943, 0.739, 0, 0];
set(legend, 'Position', rect);

set(gcf, 'Units', 'Normalized', 'OuterPosition', [0.1, 0.5, 0.8, 0.2]);

set(gca, 'ytick', []);
box on;

ylabel('');
xlabel('Time / s');

xlim([0 analysis_duration]);

saveas(fig, fullfile(folder, 'light_dark_timeline.fig'));
saveas(fig, fullfile(folder, 'light_dark_timeline.png'));


%% ===================== 2. 计算 light/dark 停留时间 =====================

light_time = sum((SFstop(lightid) - SFstart(lightid)) / fps);
dark_time = sum((SFstop(darkid) - SFstart(darkid)) / fps);

other_time = max(analysis_duration - light_time - dark_time, 0);

total_time = light_time + dark_time + other_time;

light_percent = light_time / total_time * 100;
dark_percent = dark_time / total_time * 100;
other_percent = other_time / total_time * 100;


%% ===================== 3. 计算进入暗箱次数和首次进入暗箱潜伏期 =====================

% zone: 1 = light_side, 2 = dark_side, 0 = other
zone = zeros(length(Sbehaviors), 1);
zone(lightid) = 1;
zone(darkid) = 2;

% 只保留 light/dark 的行为片段
valid_idx = find(zone > 0);
valid_zone = zone(valid_idx);
valid_start = SFstart(valid_idx);

% 因为动物一开始放在明箱，所以初始状态设为 light
current_zone = 1;

dark_entry_count = 0;
first_dark_latency = NaN;

for k = 1:length(valid_zone)

    % 只有从非 dark 进入 dark 时，才算一次进入暗箱
    if valid_zone(k) == 2 && current_zone ~= 2

        dark_entry_count = dark_entry_count + 1;

        % 第一次进入暗箱的潜伏期
        if isnan(first_dark_latency)
            first_dark_latency = (valid_start(k) - Fstop(intro_id)) / fps;
        end
    end

    current_zone = valid_zone(k);
end


%% ===================== 4. 在命令行输出结果 =====================

fprintf('\n===== Light-Dark Box Analysis Result =====\n');

fprintf('Light side time: %.2f s, %.2f%%\n', light_time, light_percent);
fprintf('Dark side time: %.2f s, %.2f%%\n', dark_time, dark_percent);
fprintf('Other/unlabeled time: %.2f s, %.2f%%\n', other_time, other_percent);

fprintf('Dark entries: %d\n', dark_entry_count);

if isnan(first_dark_latency)
    fprintf('First dark latency: No dark entry detected\n');
else
    fprintf('First dark latency: %.2f s\n', first_dark_latency);
end


%% ===================== 5. 绘制时间分布饼图 =====================

fig2 = figure(2);
clf;

time_values = [light_time, dark_time, other_time];

pie_labels = {
    sprintf('Light side\n%.1f s, %.1f%%', light_time, light_percent), ...
    sprintf('Dark side\n%.1f s, %.1f%%', dark_time, dark_percent), ...
    sprintf('Other\n%.1f s, %.1f%%', other_time, other_percent)
};

% 如果某一类时间为 0，则不画出来
valid_pie_id = time_values > 0;

pie(time_values(valid_pie_id), pie_labels(valid_pie_id));

% 颜色对应：light = red, dark = yellow, other = gray
colors = [
    1.0 0.0 0.0;
    1.0 1.0 0.0;
    0.7 0.7 0.7
];

colormap(colors(valid_pie_id, :));

if isnan(first_dark_latency)
    pie_title = sprintf('Time distribution | Dark entries = %d | No dark entry', ...
        dark_entry_count);
else
    pie_title = sprintf('Time distribution | Dark entries = %d | First dark latency = %.2f s', ...
        dark_entry_count, first_dark_latency);
end

title(pie_title);

saveas(fig2, fullfile(folder, 'light_dark_time_distribution_pie.fig'));
saveas(fig2, fullfile(folder, 'light_dark_time_distribution_pie.png'));


%% ===================== 6. 导出 Excel 汇总结果 =====================

result_table = table( ...
    light_time, ...
    dark_time, ...
    other_time, ...
    light_percent, ...
    dark_percent, ...
    other_percent, ...
    dark_entry_count, ...
    first_dark_latency, ...
    'VariableNames', { ...
        'LightTime_s', ...
        'DarkTime_s', ...
        'OtherTime_s', ...
        'LightPercent', ...
        'DarkPercent', ...
        'OtherPercent', ...
        'DarkEntries', ...
        'FirstDarkLatency_s'} );

writetable(result_table, fullfile(folder, 'light_dark_summary.xlsx'));