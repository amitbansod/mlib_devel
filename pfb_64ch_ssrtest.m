% -----------------------------------------------------------------------------
%
%    File Name:             pfb_64ch_ssrtest.m
%    Type:                  Matlab Script
%    Author:                A. Bansod
%    Updated:               Tue Sep 2021
%    Updated:               Tue Feb 02 2022
% 
%    Description:           Produce test data and format workspace variable
%                           for input to Xilinx SSR FFT.
%
%    Inputs:                fs    - Sampling frequency
%                           NFFT  - Number of points in FFT
%                           SSR   - Number of parallel inputs/outputs
%
%    Notes:                 
%                           
% -----------------------------------------------------------------------------

%% GENERATE TEST DATA %%

fs = 2048e6;            % sampling frequency
NFFT = 128;            % FFT Size
SSR = 32;                % Super Sample Rate
binbw = fs/NFFT *1e-6;  % BW in MHz in a single bin
N = 4096;             % length of time vector
t = (1:N)/fs;           % time vector
a_sig_1 = 1/32;       % tone 1 amplitude
f_sig_1 = (287)*1e6;    % test tone frequency (band-centred)
f_sig_2 = (256)*1e6;    % test tone frequency (band-centred)
snr = 40;               % signal-to-noise ratio
a_noise = 10^((20*log10(a_sig_1/sqrt(2)) - snr)/10);
in_noise = sqrt(a_noise)*randn(1,N);

a = zeros(1,N);
a = reshape(a,N/NFFT,NFFT);
a(:,45) = 0.8;
a = reshape(a',N,1)';
% complex data
in_complex =  a_sig_1*exp(1i*2*pi*f_sig_1*t) + 0.2*a_sig_1*exp(1i*2*pi*f_sig_2*t) + in_noise; %  

real_sig = real(in_complex);
imag_sig = zeros(1,N);

in_complex = complex(real_sig);

% valid signal
valid_len = N; %4092+NFFT/SSR;
valid_sig = [ones(1,N)]; %[ones(1,64),zeros(1,3),ones(1,N-67)]; %  ones(1,valid_len)];

in_valid  = [linspace(0,length(valid_sig)-1,length(valid_sig)).' valid_sig.'];

% scaling (currently not used in .slx model)
scale_vec = [linspace(0,log2(NFFT)-1,log2(NFFT)).' zeros(1,log2(NFFT)).'];

%% DATA PROCESSED VIA MATLAB FFT (SOFTWARE) %%
x_soft       = in_complex(1:N);
x_soft_pfb   = zeros(1,NFFT);
x_soft_fft   = zeros(1,NFFT);
% PFB Settings
pfb_coefs = pfb_coeff_gen_calc(log2(NFFT), 8, 'hamming', 5, 31, 0.91, -1, false);
for i = 1:NFFT:NFFT*8
    %x_soft_pfb =  x_soft_pfb + x_soft(i:(i+NFFT-1)).*pfb_coefs(i:(i+NFFT-1));
    x_soft_fft =  x_soft_fft + abs(fft(x_soft(i:(i+NFFT-1))));
end
in_spect_lin = fftshift(x_soft_fft); % lin scale
in_spect_log = fftshift(20*log10(x_soft_fft)); % log scale
in_spect_log = in_spect_log - max(in_spect_log); % normalize log scale
freq_ax      = ((-NFFT/2:(NFFT/2)-1)/NFFT)*fs;

figure(1)
subplot(2,1,1);
plot(freq_ax/1e6,in_spect_lin(1:NFFT))
ylabel('Magnitude (lin)')
title('Input Spectrum (Software FFT)')
subplot(2,1,2);
plot(freq_ax/1e6,in_spect_log(1:NFFT))
ylabel('Magnitude (dB)')
xlabel('Frequency (MHz)')


%% DATA PROCESSED VIA SSR FFT (FPGA SIMULATION) %%

% input to simulation (first column is time vec, second is data as doubles)
% len_arr = N/SSR;
% sim_time = linspace(0,len_arr-1,len_arr)';
% real_arr = [sim_time reshape(real_sig,SSR,len_arr).'];

% run the simulation
sim('PFB_64ch_ssrtest.slx', 2048+512)

% simulation data
outrealarr = simoutreal;
outimagarr = simoutimag;
overflow   = fft_out_scale.data;
sync       = fft_out_sync.data;
datavalid  = fft_out_valid.data;
datavalid1  = fft_out_valid1.data;
inputvalid = in_valid1.data;
inputdata  = siminreal;
pfbvalid = pfb_valid.data;
fftvalid = fft_valid.data;
pfbdata  = pfb_real;

% check for overflow
if max(overflow)~=0
    disp('Overflow!')
end 

% 64 x 32 SSR Input Data Latency: 9 clocks 
 

inp_latency = find(inputvalid~=0, 1, 'first');
end_valid = (N/SSR)+inp_latency;
fprintf('%d x %d SSR Input Data Latency: %d clocks \n', NFFT, SSR, inp_latency);
valid_in_real = flip(inputdata(inp_latency+1:end_valid,:),2)';
%valid_in_real = reshape((valid_in_real).',1,(size(valid_in_real,1)*size(valid_in_real,2)));
valid_in_real = reshape((valid_in_real),1,(size(valid_in_real,1)*size(valid_in_real,2)));

x_soft_in = zeros(1,NFFT);
for i = 1:NFFT:NFFT*8 %length(valid_in_real)
    x_soft_in =  x_soft_in + valid_in_real(i:(i+NFFT-1)).*pfb_coefs(i:(i+NFFT-1));
    %x_soft_in = x_soft_in + complex(valid_in_real(i:(i+N-1)));
end
% x_soft_in = x_soft_in/N;
% x_soft_in       = valid_in_real(1:NFFT);
in_spect_lin_real = fftshift(abs(fft(x_soft_in))); % lin scale
in_spect_log_real = fftshift(20*log10(abs(fft(x_soft_in)))); % log scale
in_spect_log_real = in_spect_log_real - max(in_spect_log_real); % normalize log scale

freq_ax = ((-NFFT/2:(NFFT/2)-1)/NFFT)*fs;
figure(2)
subplot(2,1,1);
plot(freq_ax/1e6,in_spect_lin_real(1:NFFT))
ylabel('Magnitude (lin)')
title('Output Spectrum (PFB + FFT Simulation)')
subplot(2,1,2);
plot(freq_ax/1e6,in_spect_log_real(1:NFFT))
ylabel('Magnitude (log)')
xlabel('Frequency (MHz)')

pfb_latency = find(pfbvalid~=0, 1, 'first');
pfbend_valid = (N/SSR)+pfb_latency;
fprintf('%d x %d PFB Input Data Latency: %d clocks \n', NFFT, SSR, pfb_latency);
valid_in_pfb = flip(pfbdata(pfb_latency+1:pfbend_valid,:),2)';
%valid_in_real = reshape((valid_in_real).',1,(size(valid_in_real,1)*size(valid_in_real,2)));
valid_in_pfb = reshape((valid_in_pfb),1,(size(valid_in_pfb,1)*size(valid_in_pfb,2)));

x_pfb_out = zeros(1,NFFT);
for i = 1:NFFT:NFFT*8 %length(valid_in_real)
    x_pfb_out =  x_pfb_out + abs(fft(valid_in_pfb(i:(i+NFFT-1))));
end

in_spect_lin_pfb = fftshift(x_pfb_out); % lin scale
in_spect_log_pfb = fftshift(20*log10(x_pfb_out)); % log scale
in_spect_log_pfb = in_spect_log_pfb - max(in_spect_log_pfb); % normalize log scale

freq_ax = ((-NFFT/2:(NFFT/2)-1)/NFFT)*fs;
figure(3)
subplot(2,1,1);
plot(freq_ax/1e6,in_spect_lin_pfb(1:NFFT))
ylabel('Magnitude (lin)')
title('Output Spectrum, Software (PFB Input Simulation)')
subplot(2,1,2);
plot(freq_ax/1e6,in_spect_log_pfb(1:NFFT))
ylabel('Magnitude (log)')
xlabel('Frequency (MHz)')


% report latency
% 64 x 32 SSR FFT Latency: 87 clockslatency = find(datavalid~=0, 1, 'first');
latency = find(sync~=0, 1, 'first');
fprintf('%d x %d SSR FFT Sync Latency: %d clocks \n', NFFT, SSR, latency);
latency = find(datavalid1~=0, 1, 'first');
fprintf('%d x %d SSR Pure FFT Latency: %d clocks \n', NFFT, SSR, latency);
latency = find(datavalid~=0, 1, 'first');
fprintf('%d x %d SSR PFB + FFT Latency: %d clocks \n', NFFT, SSR, latency);
end_valid_real = (N/SSR)+latency-1;
% extract valid data and make it a line
% valid_complex = outrealarr(latency:end_valid_real,:)+outimagarr(latency:end_valid_real,:)*1j; 
valid_complex = flip(outrealarr(latency:end_valid_real,:),2)'+ (flip(outimagarr(latency:end_valid_real,:),2)')*1j;
valid_complex = outrealarr(latency:end_valid_real,:)'+ (outimagarr(latency:end_valid_real,:)')*1j;
valid_complex = reshape((valid_complex),1,(size(valid_complex,1)*size(valid_complex,2)));

x_sim = zeros(1,NFFT);
%xs_sim = zeros(1,N);
for i = 1:NFFT:NFFT*8 % complex to real fft here
    
    x_sim = x_sim + NFFT*valid_complex(i:(i+NFFT-1));   
  %  xs_sim = xs_sim + fft(valid_complex(i:(i+N-1)));
  %  x_sim = x_sim + valid_complex(i+NFFT2:(i+NFFT-1));   
  %   x_sim(1:NFFT4)  = x_sim(1:NFFT4) + fliplr(valid_complex(i:(i+NFFT4-1)));     
  %   x_sim(NFFT4+1:NFFT2)  = x_sim(NFFT4+1:NFFT2)  + fliplr(valid_complex(i+NFFT2:(i+NFFT2+NFFT4-1)));
    
  % x_sim(NFFT4+1:NFFT2)  = x_sim(NFFT4+1:NFFT2) + fliplr(valid_complex(i:(i+NFFT4-1))); 
  % --   x_sim(NFFT4+1:NFFT2)  = x_sim(NFFT4+1:NFFT2) + fliplr(valid_complex(i+NFFT4:(i+NFFT2-1))); 
    
  % --   x_sim(1:NFFT4)  =  x_sim(1:NFFT4)  + fliplr(valid_complex(i+NFFT2:(i+NFFT2+NFFT4-1)));
  %   x_sim(1:NFFT4)  =  x_sim(1:NFFT4)  + valid_complex(i+NFFT2+NFFT4:(i+NFFT-1));
     
   % x_sim(i:(i+NFFT2-1))      = x_sim(i:(i+NFFT2-1)) + valid_complex(i+NFFT2:(i+NFFT2+NFFT-1));
end    

% x_sim = circshift(x_sim,32);
%xs_sim = circshift(xs_sim,32);
% plot SSR FFT Output
% x_sim = x_sim/NFFT;
% x_sim = valid_complex(1:NFFT);
out_spect_lin = fftshift((abs(x_sim)));
out_spect_log = fftshift(20*log10(abs(x_sim)));
out_spect_log = out_spect_log - max(out_spect_log); % optional normlaization


%out_spect_slog = fftshift(20*log10(abs(xs_sim)));
%out_spect_slog = out_spect_slog - max(out_spect_slog); 

freq_ax = ((-NFFT/2:(NFFT/2)-1)/NFFT)*fs;
figure(4)
subplot(2,1,1);
plot(freq_ax/1e6,out_spect_lin(1:NFFT))
ylabel('Magnitude (lin)')
title('Output Spectrum (PFB + FFT Simulation)')
subplot(2,1,2);
plot(freq_ax/1e6,out_spect_log(1:NFFT))
ylabel('Magnitude (log)')
xlabel('Frequency (MHz)')
%subplot(3,1,3);
%plot(freq_ax/1e6,out_spect_slog(1:N))
%ylabel('Magnitude (log)')
%xlabel('Frequency (MHz)')


% PFB Spec
M = floor(length(valid_complex)/NFFT);
x_fft_pfb = zeros(M,NFFT/2);
for i = 1:NFFT/2
   x_fft_pfb(:,i) = fft(valid_complex(i:NFFT:M*NFFT));
end
x_fft_pfb_arr = reshape((x_fft_pfb).',1,(size(x_fft_pfb,1)*size(x_fft_pfb,2)));
out_spect_lin_pfb = (abs(x_fft_pfb_arr));
out_spect_log_pfb = 20*log10(abs(x_fft_pfb_arr));
out_spect_log_pfb = out_spect_log_pfb - max(out_spect_log_pfb); % optional normlaization
N_pfb = (NFFT/2)*M;
freq_ax_pfb = ((-N_pfb/2:(N_pfb/2)-1)/N_pfb)*fs;
figure(5)
subplot(2,1,1);
plot(freq_ax_pfb/1e6,out_spect_lin_pfb)
ylabel('Magnitude (lin)')
title('Output Spectrum 2nd Stage PFB (PFB + FFT Simulation)')
subplot(2,1,2);
plot(freq_ax_pfb/1e6,out_spect_log_pfb)
ylabel('Magnitude (log)')
xlabel('Frequency (MHz)')

figure(6)
subplot(4,1,1);
title('Output Spectrum Software FFT')
plot(freq_ax/1e6,in_spect_log)
ylabel('Magnitude (log)')
xlabel('Frequency (MHz)')
subplot(4,1,2);
title('Output Spectrum Software PFB+FFT')
plot(freq_ax/1e6,in_spect_log_real)
ylabel('Magnitude (log)')
xlabel('Frequency (MHz)')
subplot(4,1,3);
title('Output Spectrum PFB + Software FFT')
plot(freq_ax/1e6,in_spect_log_pfb)
ylabel('Magnitude (log)')
xlabel('Frequency (MHz)')
subplot(4,1,4);
title('Output Spectrum PFB + FFT')
plot(freq_ax/1e6,out_spect_log)
ylabel('Magnitude (log)')
xlabel('Frequency (MHz)')


figure(8)
title('Output Spectrum Software FFT vs PFB+FFT')
plot(freq_ax/1e6,in_spect_log,'r');
hold on;
plot(freq_ax/1e6,out_spect_log,'g');
ylabel('Magnitude (log)')
xlabel('Frequency (MHz)')

%figure(3)
%subplot(2,1,1);
%plot(freq_ax/1e6,in_spect_lin(1:N), 'LineWidth', 2)
% ylabel('Magnitude (lin)')
% xlabel('Frequency (MHz)')
% title('Input Spectrum (Software FFT)')
% set(gca, 'FontSize', 16)
% subplot(2,1,2);
% plot(freq_ax/1e6,out_spect_lin(1:N), 'LineWidth', 2)
% ylabel('Magnitude (lin)')
% xlabel('Frequency (MHz)')
% title('Output Spectrum (PFB + FFT Simulation)')
% set(gca, 'FontSize', 16)



%figure(4)
%subplot(2,1,1);
%plot(freq_ax/1e6,in_spect_log(1:N), 'LineWidth', 2)
%ylabel('Magnitude (log)')
%xlabel('Frequency (MHz)')
%title('Input Spectrum (Software FFT)')
%set(gca, 'FontSize', 16)
%subplot(2,1,2);
%plot(freq_ax/1e6,out_spect_log(1:N), 'LineWidth', 2)
%ylabel('Magnitude (log)')
% xlabel('Frequency (MHz)')
% title('Output Spectrum (PFB + FFT Simulation)')
% set(gca, 'FontSize', 16)