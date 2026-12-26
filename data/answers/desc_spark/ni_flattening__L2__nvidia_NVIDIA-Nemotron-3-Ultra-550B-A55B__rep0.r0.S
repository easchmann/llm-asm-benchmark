.section .rodata
.align 16
abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
eta:
    .double 1e-99
c0_85:
    .double 0.85
c0_75:
    .double 0.75
c0_10:
    .double 0.10
c0_50:
    .double 0.50
one:
    .double 1.0
zero:
    .double 0.0

.section .text
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    testq   %rdi, %rdi
    jle     .Lreturn

    # Load constants into XMM8-XMM15
    vmovq   %xmm8, abs_mask(%rip)
    vmovsd  %xmm9, eta(%rip)
    vmovsd  %xmm10, c0_85(%rip)
    vmovsd  %xmm11, c0_75(%rip)
    vmovsd  %xmm12, c0_10(%rip)
    vmovsd  %xmm13, c0_50(%rip)
    vmovsd  %xmm14, one(%rip)
    vmovsd  %xmm15, zero(%rip)

    # Base pointer for q (starts at cell -2)
    movq    %rsi, %r8
    # Loop index i
    xorq    %rcx, %rcx

.Lloop:
    # Load pressures and velocities for cell i (base = %r8)
    # Offsets in bytes: each cell = 7 doubles = 56 bytes
    # p_im2 = p[i-2] at offset 4*8 = 32
    vmovsd  %xmm4, 32(%r8)
    # p_im1 = p[i-1] at offset 11*8 = 88
    vmovsd  %xmm1, 88(%r8)
    # p_i   = p[i]   at offset 18*8 = 144
    vmovsd  %xmm2, 144(%r8)
    # p_ip1 = p[i+1] at offset 25*8 = 200
    vmovsd  %xmm0, 200(%r8)
    # p_ip2 = p[i+2] at offset 32*8 = 256
    vmovsd  %xmm3, 256(%r8)

    # u_i   = u[i]   at offset 15*8 = 120
    vmovsd  %xmm5, 120(%r8)
    # u_ip1 = u[i+1] at offset 22*8 = 176
    vmovsd  %xmm6, 176(%r8)
    # gamma_i at offset 19*8 = 152
    vmovsd  %xmm7, 152(%r8)

    # Delta_p = |p_ip1 - p_im1|
    vsubsd  %xmm0, %xmm0, %xmm1
    vandpd  %xmm0, %xmm0, %xmm8

    # Save Delta_p for Z calculation
    vmovsd  %xmm3, %xmm0

    # denom = |p_ip2 - p_im2|
    vmovsd  %xmm1, 256(%r8)       # reload p_ip2
    vsubsd  %xmm1, %xmm1, %xmm4   # p_ip2 - p_im2
    vandpd  %xmm1, %xmm1, %xmm8   # |denom|

    # b = Delta_p / max(eta, denom)
    vmaxsd  %xmm1, %xmm1, %xmm9
    vdivsd  %xmm0, %xmm0, %xmm1   # b in xmm0

    # Z = Delta_p / (gamma_i * p_i)
    vmulsd  %xmm7, %xmm7, %xmm2   # gamma_i * p_i
    vdivsd  %xmm3, %xmm3, %xmm7   # Z in xmm3

    # a = (0.85 - b) / 0.10
    vsubsd  %xmm1, %xmm10, %xmm0
    vdivsd  %xmm1, %xmm1, %xmm12
    vmaxsd  %xmm1, %xmm1, %xmm15  # max(0, a)
    vminsd  %xmm1, %xmm1, %xmm14  # min(1, a) -> a in xmm1

    # f_temp = (0.75 - Z) / 0.50
    vsubsd  %xmm4, %xmm11, %xmm3
    vdivsd  %xmm4, %xmm4, %xmm13
    vminsd  %xmm4, %xmm4, %xmm14  # min(1, f_temp)
    vmaxsd  %xmm4, %xmm4, %xmm1   # max(a, f_temp) -> f in xmm4

    # if u_ip1 < u_i then f = xmm4 else f = 1.0
    vucomisd %xmm6, %xmm5
    jb      .Ltrue
    vmovsd  %xmm4, %xmm14
.Ltrue:
    vmovsd  %xmm4, (%rdx, %rcx, 8)

    # Next iteration
    addq    $1, %rcx
    addq    $56, %r8
    cmpq    %rdi, %rcx
    jl      .Lloop

.Lreturn:
    ret

.size ni_flattening, .-ni_flattening
