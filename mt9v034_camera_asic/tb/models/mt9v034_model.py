"""
MT9V034 Image Sensor Behavioral Model
Generates test patterns for verification
"""

import cocotb
from cocotb.triggers import RisingEdge, Timer
from cocotb.clock import Clock
import random


class MT9V034Model:
    """Behavioral model of MT9V034 image sensor"""
    
    def __init__(self, dut, width=752, height=480, pixel_clk_period_ns=37):
        """
        Initialize sensor model
        
        Args:
            dut: Device under test
            width: Frame width in pixels (default 752)
            height: Frame height in lines (default 480)
            pixel_clk_period_ns: Pixel clock period in ns (default 37ns = 27MHz)
        """
        self.dut = dut
        self.width = width
        self.height = height
        self.pixel_clk_period_ns = pixel_clk_period_ns
        self.pattern = "ramp"
        
    async def start_pixel_clock(self):
        """Start pixel clock generation"""
        cocotb.start_soon(Clock(self.dut.s_pixclk, self.pixel_clk_period_ns, units="ns").start())
        
    def set_pattern(self, pattern_name):
        """
        Set test pattern type
        
        Args:
            pattern_name: "ramp", "checkerboard", "vertical_bars", "horizontal_bars", "random"
        """
        self.pattern = pattern_name
        
    def generate_pixel(self, x, y):
        """
        Generate pixel value based on pattern
        
        Args:
            x: Pixel X coordinate
            y: Pixel Y coordinate
            
        Returns:
            10-bit pixel value
        """
        if self.pattern == "ramp":
            return (x + y) & 0x3FF
        elif self.pattern == "checkerboard":
            if ((x // 8) + (y // 8)) % 2 == 0:
                return 0x3FF
            else:
                return 0x000
        elif self.pattern == "vertical_bars":
            if (x // 32) % 2 == 0:
                return 0x3FF
            else:
                return 0x000
        elif self.pattern == "horizontal_bars":
            if (y // 32) % 2 == 0:
                return 0x3FF
            else:
                return 0x000
        elif self.pattern == "random":
            return random.randint(0, 0x3FF)
        elif self.pattern == "gradient_x":
            return (x * 0x3FF) // self.width
        elif self.pattern == "gradient_y":
            return (y * 0x3FF) // self.height
        else:
            return 0x200
            
    async def send_frame(self):
        """Send one complete frame"""
        # Inter-frame gap
        self.dut.s_frame_valid.value = 0
        self.dut.s_line_valid.value = 0
        self.dut.s_dout.value = 0
        
        for _ in range(10):
            await RisingEdge(self.dut.s_pixclk)
        
        # Frame start
        self.dut.s_frame_valid.value = 1
        
        for y in range(self.height):
            # Inter-line gap (horizontal blanking)
            self.dut.s_line_valid.value = 0
            for _ in range(4):
                await RisingEdge(self.dut.s_pixclk)
            
            # Line start
            self.dut.s_line_valid.value = 1
            
            # Send pixels
            for x in range(self.width):
                pixel_val = self.generate_pixel(x, y)
                self.dut.s_dout.value = pixel_val
                await RisingEdge(self.dut.s_pixclk)
            
            # Line end
            self.dut.s_line_valid.value = 0
            await RisingEdge(self.dut.s_pixclk)
        
        # Frame end
        self.dut.s_frame_valid.value = 0
        
        for _ in range(10):
            await RisingEdge(self.dut.s_pixclk)
            
    async def continuous_streaming(self, num_frames=None):
        """
        Continuously stream frames
        
        Args:
            num_frames: Number of frames to send (None = infinite)
        """
        frame_count = 0
        while True:
            await self.send_frame()
            frame_count += 1
            
            if num_frames is not None and frame_count >= num_frames:
                break
                
    async def initialize_outputs(self):
        """Initialize all sensor outputs to safe values"""
        self.dut.s_frame_valid.value = 0
        self.dut.s_line_valid.value = 0
        self.dut.s_dout.value = 0
