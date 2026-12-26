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
c_abs_mask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff  # 128-bit absolute value mask

.section .text
.align 16

# Macro for one inner iteration (ii = i-1, i, i+1)
# Input: %r11 = cell_base address for current ii
# Uses/Modifies: %xmm0 (m), %xmm1-%xmm9 (temporaries)
# Preserves: %xmm10-%xmm15 (constants)
.macro INNER_ITER
    # Load pressure values: p_ip1, p_im1, p_ip2, p_im2
    vmovsd  88(%r11), %xmm6       # PRES(ii+1)   offset 56+32=88
    vmovsd -24(%r11), %xmm7       # PRES(ii-1)   offset -56+32=-24
    vmovsd 144(%r11), %xmm8       # PRES(ii+2)   offset 112+32=144
    vmovsd -80(%r11), %xmm9       # PRES(ii-2)   offset -112+32=-80

    # dp = p_ip1 - p_im1
    vmovapd %xmm6, %xmm2
    vsubsd  %xmm7, %xmm2, %xmm2   # %xmm2 = dp

    # dp2 = p_ip2 - p_im2
    vmovapd %xmm8, %xmm3
    vsubsd  %xmm9, %xmm3, %xmm3   # %xmm3 = dp2

    # ad = |dp|
    vmovapd %xmm2, %xmm1
    vandpd  %xmm15, %xmm1, %xmm1  # %xmm1 = ad

    # ad2 = |dp2|
    vmovapd %xmm3, %xmm4
    vandpd  %xmm15, %xmm4, %xmm4  # %xmm4 = ad2

    # beta = ad / max(ad2, 1e-99)
    vmaxsd  %xmm14, %xmm4, %xmm4  # %xmm4 = max(ad2, 1e-99)
    vdivsd  %xmm4, %xmm1, %xmm5   # %xmm5 = beta (ad kept in %xmm1)

    # Load pres_ii and gam_ii
    vmovsd  32(%r11), %xmm6       # PRES(ii)
    vmovsd  40(%r11), %xmm7       # GAMC(ii)
    vmulsd  %xmm6, %xmm7, %xmm7   # %xmm7 = gam_ii * pres_ii

    # z = ad / (gam_ii * pres_ii)
    vdivsd  %xmm7, %xmm1, %xmm2   # %xmm2 = z

    # f = (0.85 - beta) / 0.1
    vmovapd %xmm10, %xmm4         # 0.85
    vsubsd  %xmm5, %xmm4, %xmm4   # 0.85 - beta
    vmovapd %xmm10, %xmm6         # 0.85
    vsubsd  %xmm11, %xmm6, %xmm6  # 0.1 = 0.85 - 0.75
    vdivsd  %xmm6, %xmm4, %xmm4   # %xmm4 = f

    # f = min(f, 1.0)
    vminsd  %xmm13, %xmm4, %xmm4
    # f = max(f, 0.0)
    vxorpd  %xmm6, %xmm6, %xmm6   # 0.0
    vmaxsd  %xmm6, %xmm4, %xmm4

    # Conditional: if VELX(ii+1) < VELX(ii-1)
    vmovsd  64(%r11), %xmm6       # VELX(ii+1)  offset 56+8=64
    vmovsd -48(%r11), %xmm7       # VELX(ii-1)  offset -56+8=-48
    vcmpltsd %xmm7, %xmm6, %xmm8  # mask = (vx_ip1 < vx_im1) in low 64 bits

    # fz = (0.75 - z) / 0.5
    vmovapd %xmm11, %xmm9         # 0.75
    vsubsd  %xmm2, %xmm9, %xmm9   # 0.75 - z
    vmovapd %xmm11, %xmm6         # 0.75
    vsubsd  %xmm12, %xmm6, %xmm6  # 0.5 = 0.75 - 0.25
    vdivsd  %xmm6, %xmm9, %xmm9   # %xmm9 = fz

    # fz = min(fz, 1.0)
    vminsd  %xmm13, %xmm9, %xmm9
    # f_new = max(f, fz)
    vmaxsd  %xmm4, %xmm9, %xmm9

    # f = mask ? f_new : 1.0  (using bitwise blend to avoid vblendvpd %xmm0 clobber)
    vandpd   %xmm8, %xmm9, %xmm9       # %xmm9 = mask & f_new
    vandnpd  %xmm8, %xmm13, %xmm6      # %xmm6 = ~mask & 1.0
    vorpd    %xmm6, %xmm9, %xmm4       # %xmm4 = f

    # m = min(m, f)
    vminsd  %xmm4, %xmm0, %xmm0
.endm

.align 16
.globl spark_flattening
.type spark_flattening, @function

spark_flattening:
    # Arguments:
    #   %rdi = n (long)
    #   %rsi = q (const double*)
    #   %rdx = flat (double*)

    # Caller-saved registers used: %r8, %r9, %r10, %r11, %xmm0-%xmm15
    # No callee-saved registers used.

    # Compute base pointer: q + 7*3*8 = q + 168
    leaq    168(%rsi), %r8        # %r8 = base address for cell 0

    # Load constants into XMM registers
    vmovsd  c_0p85(%rip), %xmm10     # 0.85
    vmovsd  c_0p75(%rip), %xmm11     # 0.75
    vmovsd  c_0p25(%rip), %xmm12     # 0.25
    vmovsd  c_1p0(%rip),  %xmm13     # 1.0
    vmovsd  c_1e_99(%rip), %xmm14    # 1e-99
    vmovdqa c_abs_mask(%rip), %xmm15 # absolute value mask (128-bit)

    # Loop index i in %r9, stride 56*i in %r10
    xorq    %r9, %r9                 # i = 0
    xorq    %r10, %r10               # 56*i = 0

.Loop_i:
    cmpq    %r9, %rdi                # compare i with n
    jge     .Lend                    # if i >= n, exit

    # Initialize m = 1.0 for this i
    vmovapd %xmm13, %xmm0            # %xmm0 = m = 1.0

    # ----- Inner iteration for ii = i-1 -----
    leaq    -56(%r8, %r10), %r11     # cell_base = base + 56*(i-1)
    INNER_ITER

    # ----- Inner iteration for ii = i -----
    leaq    (%r8, %r10), %r11        # cell_base = base + 56*i
    INNER_ITER

    # ----- Inner iteration for ii = i+1 -----
    leaq    56(%r8, %r10), %r11      # cell_base = base + 56*(i+1)
    INNER_ITER

    # Store result flat[i] = m
    vmovsd  %xmm0, (%rdx, %r9, 8)

    # Next i
    incq    %r9
    addq    $56, %r10                # 56*(i+1)
    jmp     .Loop_i

.Lend:
    ret

.size spark_flattening, .-spark_flattening
