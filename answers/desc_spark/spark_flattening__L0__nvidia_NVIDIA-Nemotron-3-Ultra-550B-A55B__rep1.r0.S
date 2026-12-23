# spark_flattening.S
# x86-64 AVX2 implementation of spark_flattening
# System V ABI, GNU assembler, AT&T syntax

.section .rodata
.align 32
c_0p85:     .double 0.85
c_0p75:     .double 0.75
c_0p25:     .double 0.25
c_1p0:      .double 1.0
c_1e_99:    .double 1e-99
c_sign_mask:.quad 0x7fffffffffffffff   # mask to clear sign bit (absolute value)

.section .text
.align 16
.globl spark_flattening
.type spark_flattening, @function

spark_flattening:
    # Arguments:
    #   rdi = n (long)
    #   rsi = q (const double*)
    #   rdx = flat (double*)

    # Caller-saved registers used: r8, r9, r10, r11, xmm0-xmm15
    # No callee-saved registers used.

    # Compute base pointer: q + 7*3*8 = q + 168
    lea     r8, [rsi + 168]        # r8 = base address for cell 0

    # Load constants into XMM registers (scalar doubles in low 64 bits)
    vmovsd  xmm10, c_0p85(%rip)    # 0.85
    vmovsd  xmm11, c_0p75(%rip)    # 0.75
    vmovsd  xmm12, c_0p25(%rip)    # 0.25
    vmovsd  xmm13, c_1p0(%rip)     # 1.0
    vmovsd  xmm14, c_1e_99(%rip)   # 1e-99
    vmovq   xmm15, c_sign_mask(%rip) # absolute value mask

    # Loop index i in r9, stride 56*i in r10
    xor     r9, r9                 # i = 0
    xor     r10, r10               # 56*i = 0

.Loop_i:
    cmp     r9, rdi                # compare i with n
    jge     .Lend                  # if i >= n, exit

    # Initialize m = 1.0 for this i
    vmovapd xmm0, xmm13            # xmm0 = m = 1.0

    # ----- Inner iteration for ii = i-1 -----
    lea     r11, [r8 + r10 - 56]   # cell_base = base + 56*(i-1)
    INNER_ITER

    # ----- Inner iteration for ii = i -----
    lea     r11, [r8 + r10]        # cell_base = base + 56*i
    INNER_ITER

    # ----- Inner iteration for ii = i+1 -----
    lea     r11, [r8 + r10 + 56]   # cell_base = base + 56*(i+1)
    INNER_ITER

    # Store result flat[i] = m
    vmovsd  [rdx + r9*8], xmm0

    # Next i
    inc     r9
    add     r10, 56                # 56*(i+1)
    jmp     .Loop_i

.Lend:
    ret

# Macro for one inner iteration (ii = i-1, i, i+1)
# Input: r11 = cell_base address for current ii
# Uses/Modifies: xmm0 (m), xmm1-xmm9 (temporaries)
# Preserves: xmm10-xmm15 (constants)
.macro INNER_ITER
    # Load pressure values: p_ip1, p_im1, p_ip2, p_im2
    vmovsd  xmm6, [r11 + 88]       # PRES(ii+1)  offset 56+32=88
    vmovsd  xmm7, [r11 - 24]       # PRES(ii-1)  offset -56+32=-24
    vmovsd  xmm8, [r11 + 144]      # PRES(ii+2)  offset 112+32=144
    vmovsd  xmm9, [r11 - 80]       # PRES(ii-2)  offset -112+32=-80

    # dp = p_ip1 - p_im1
    vmovapd xmm2, xmm6
    vsubsd  xmm2, xmm7             # xmm2 = dp

    # dp2 = p_ip2 - p_im2
    vmovapd xmm3, xmm8
    vsubsd  xmm3, xmm9             # xmm3 = dp2

    # ad = |dp|
    vmovapd xmm1, xmm2
    vandpd  xmm1, xmm15            # xmm1 = ad

    # ad2 = |dp2|
    vmovapd xmm4, xmm3
    vandpd  xmm4, xmm15            # xmm4 = ad2

    # beta = ad / max(ad2, 1e-99)
    vmaxsd  xmm4, xmm4, xmm14      # xmm4 = max(ad2, 1e-99)
    vdivsd  xmm5, xmm1, xmm4       # xmm5 = beta (keep ad in xmm1)

    # Load pres_ii and gam_ii
    vmovsd  xmm6, [r11 + 32]       # PRES(ii)
    vmovsd  xmm7, [r11 + 40]       # GAMC(ii)
    vmulsd  xmm7, xmm7, xmm6       # xmm7 = gam_ii * pres_ii

    # z = ad / (gam_ii * pres_ii)
    vdivsd  xmm2, xmm1, xmm7       # xmm2 = z

    # f = (0.85 - beta) / 0.1
    vmovapd xmm4, xmm10            # 0.85
    vsubsd  xmm4, xmm4, xmm5       # 0.85 - beta
    vmovapd xmm6, xmm10            # 0.85
    vsubsd  xmm6, xmm6, xmm11      # 0.1 = 0.85 - 0.75
    vdivsd  xmm4, xmm4, xmm6       # xmm4 = f

    # f = min(f, 1.0)
    vminsd  xmm4, xmm4, xmm13
    # f = max(f, 0.0)
    vxorpd  xmm6, xmm6, xmm6       # 0.0
    vmaxsd  xmm4, xmm4, xmm6

    # Conditional: if VELX(ii+1) < VELX(ii-1)
    vmovsd  xmm6, [r11 + 64]       # VELX(ii+1) offset 56+8=64
    vmovsd  xmm7, [r11 - 48]       # VELX(ii-1) offset -56+8=-48
    vcmpltsd xmm8, xmm6, xmm7      # mask = (vx_ip1 < vx_im1)

    # fz = (0.75 - z) / 0.5
    vmovapd xmm9, xmm11            # 0.75
    vsubsd  xmm9, xmm9, xmm2       # 0.75 - z
    vmovapd xmm6, xmm11            # 0.75
    vsubsd  xmm6, xmm6, xmm12      # 0.5 = 0.75 - 0.25
    vdivsd  xmm9, xmm9, xmm6       # xmm9 = fz

    # fz = min(fz, 1.0)
    vminsd  xmm9, xmm9, xmm13
    # f_new = max(f, fz)
    vmaxsd  xmm9, xmm4, xmm9

    # f = mask ? f_new : 1.0
    vblendvpd xmm4, xmm13, xmm9, xmm8

    # m = min(m, f)
    vminsd  xmm0, xmm0, xmm4
.endm

.size spark_flattening, .-spark_flattening
