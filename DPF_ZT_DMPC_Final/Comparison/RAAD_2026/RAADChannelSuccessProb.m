function [probability, typicalLogLoss, otherLogLoss] = RAADChannelSuccessProb(distance, channel, txDbm, thresholdDbm)
% Conditional success for exponential fading. Distances are in metres.
if nargin < 2 || isempty(channel), defaults = RAADDefaultConfig(); channel = defaults.channel; end
if nargin < 3 || isempty(txDbm), txDbm = channel.txDbm; end
if nargin < 4 || isempty(thresholdDbm), thresholdDbm = channel.thresholdDbm; end
validateattributes(distance,{'numeric'},{'real','finite','nonnegative'});
validateattributes(txDbm,{'numeric'},{'real','finite'});
validateattributes(thresholdDbm,{'numeric'},{'real','finite'});
alpha = channel.pathLossExponent;
assert(alpha>2 && channel.fadingShape==1 && all([channel.Gt channel.gt channel.typicalInterferenceGain]>0), ...
    'RAAD:ChannelModel','This conditional Laplace form assumes alpha > 2 and unit fading shape.');
% The transmitter sweep varies tagged-link power and holds interference fixed.
scale = 10.^((thresholdDbm-channel.sensitivityReferenceDbm+channel.interferenceDbm-txDbm)/10)/channel.Gt;
typicalRadius = (scale.*channel.typicalInterferenceGain).^(1/alpha).*distance;
otherRadius = (scale.*channel.gt).^(1/alpha).*distance;
typicalLogLoss = 2*channel.vehicleLineDensity*pi/(alpha*sin(pi/alpha))*typicalRadius;
surfaceDensity = channel.lineDensity*channel.vehicleLineDensity;
otherLogLoss = 2*pi*surfaceDensity*pi/(alpha*sin(2*pi/alpha))*otherRadius.^2;
probability = exp(-typicalLogLoss-otherLogLoss);
end
