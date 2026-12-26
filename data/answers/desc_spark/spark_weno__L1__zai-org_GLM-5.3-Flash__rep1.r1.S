# spark_weno — WENO5 reconstruction with flattening and positivity clamping.
# GNU assembler (AT&T syntax), x86-64 System V, AVX (128-bit).
# Exported: spark_weno

    .section .rodata
    .align 16
cst_abs:      .quad 0x7fffffffffffffff      # |x| mask (and padding for 16B operand)
              .quad 0
cst_b312:     .double 1.08333333333333333333   # 13/12
cst_quarter:  .double 0.25                     # 1/4
cst_one:      .double 1.0
cst_zero:     .double 0.0
cst_eps:      .double 1e-36
cst_p1:       .double 0.1
cst_p6:       .double 0.6
cst_p3:       .double 0.3
cst_two:      .double 2.0
cst_three:    .double 3.0
cst_four:     .double 4.0
cst_five:     .double 5.0
cst_six:      .double 6.0
cst_seven:    .double 7.0
cst_eleven:   .double 11.0

    .text
    .p2align 4
    .globl spark_weno
    .type  spark_weno, @function
spark_weno:
    # args: n=rdi, q=rsi, flat=rdx, smalldens=xmm0, smallpres=xmm1, qm=rcx, qp=r8
    # Save callee-saved xmm8..xmm15 (System V requires preserving them).
    subq    $160, %rsp
    vmovups %xmm8,  0(%rsp)
    vmovups %xmm9,  16(%rsp)
    vmovups %xmm10, 32(%rsp)
    vmovups %xmm11, 48(%rsp)
    vmovups %xmm12, 64(%rsp)
    vmovups %xmm13, 80(%rsp)
    vmovups %xmm14, 96(%rsp)
    vmovups %xmm15, 112(%rsp)
    vmovsd  %xmm0, 128(%rsp)                # save smalldens
    vmovsd  %xmm1, 136(%rsp)                # save smallpres
    # rsi -> base of cell (i-2).  Cell j's data starts at byte offset 56*(j+2),
    # so for cell i the five stenciled cells hold variable v at
    # (%rsi,%r9) = cell i-2, 56(%rsi,%r9) = cell i-1, ..., 224(%rsi,%r9) = cell i+2.

.Lcell:
    vmovsd  (%rdx), %xmm10                  # f = flat[i]
    addq    $8, %rdx
    xorl    %r9d, %r9d                      # r9 = 8*v  (byte offset within a cell)

.Lvar:
    # s0..s4 = variable v of cells i-2 .. i+2
    vmovsd  (%rsi,%r9),   %xmm0
    vmovsd  56(%rsi,%r9), %xmm1
    vmovsd  112(%rsi,%r9),%xmm2
    vmovsd  168(%rsi,%r9),%xmm3
    vmovsd  224(%rsi,%r9),%xmm4

    # ---- b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 -> xmm7
    vmulsd  cst_two(%rip),   %xmm1, %xmm5   # 2*s1
    vsubsd  %xmm5, %xmm0, %xmm5             # s0 - 2*s1
    vaddsd  %xmm2, %xmm5, %xmm5             # s0 - 2*s1 + s2
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  cst_b312(%rip), %xmm5, %xmm7
    vmulsd  cst_four(%rip),  %xmm1, %xmm6   # 4*s1
    vsubsd  %xmm6, %xmm0, %xmm6             # s0 - 4*s1
    vmulsd  cst_three(%rip), %xmm2, %xmm5   # 3*s2
    vaddsd  %xmm5, %xmm6, %xmm6             # s0 - 4*s1 + 3*s2
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  cst_quarter(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm7, %xmm7             # b1

    # ---- b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 -> xmm8
    vmulsd  cst_two(%rip),   %xmm2, %xmm5   # 2*s2
    vsubsd  %xmm5, %xmm1, %xmm5             # s1 - 2*s2
    vaddsd  %xmm3, %xmm5, %xmm5             # s1 - 2*s2 + s3
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  cst_b312(%rip), %xmm5, %xmm8
    vsubsd  %xmm3, %xmm1, %xmm6             # s1 - s3
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  cst_quarter(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm8, %xmm8             # b2

    # ---- b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 -> xmm9
    vmulsd  cst_two(%rip),   %xmm3, %xmm5   # 2*s3
    vsubsd  %xmm5, %xmm2, %xmm5             # s2 - 2*s3
    vaddsd  %xmm4, %xmm5, %xmm5             # s2 - 2*s3 + s4
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  cst_b312(%rip), %xmm5, %xmm5
    vmulsd  cst_three(%rip), %xmm2, %xmm6   # 3*s2
    vmulsd  cst_four(%rip),  %xmm3, %xmm12  # 4*s3
    vsubsd  %xmm12, %xmm6, %xmm6            # 3*s2 - 4*s3
    vaddsd  %xmm4, %xmm6, %xmm6             # 3*s2 - 4*s3 + s4
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  cst_quarter(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm9             # b3

    # ---- tau = |b1-b3|;  c_k = 1 + tau/(b_k + 1e-36)
    vsubsd  %xmm9, %xmm7, %xmm11            # b1 - b3
    vandpd  cst_abs(%rip), %xmm11, %xmm11   # tau
    vaddsd  cst_eps(%rip), %xmm7, %xmm5
    vdivsd  %xmm5, %xmm11, %xmm5            # tau / (b1 + eps)
    vaddsd  cst_one(%rip), %xmm5, %xmm7     # c1  (xmm7)
    vaddsd  cst_eps(%rip), %xmm8, %xmm6
    vdivsd  %xmm6, %xmm11, %xmm6
    vaddsd  cst_one(%rip), %xmm6, %xmm8     # c2  (xmm8)
    vaddsd  cst_eps(%rip), %xmm9, %xmm12
    vdivsd  %xmm12, %xmm11, %xmm12
    vaddsd  cst_one(%rip), %xmm12, %xmm9    # c3  (xmm9)

    # ---- right face:  d = (0.1, 0.6, 0.3)
    vmulsd  cst_p1(%rip), %xmm7, %xmm5      # a1 = 0.1*c1
    vmulsd  cst_p6(%rip), %xmm8, %xmm6      # a2 = 0.6*c2
    vmulsd  cst_p3(%rip), %xmm9, %xmm12     # a3 = 0.3*c3
    vaddsd  %xmm6, %xmm5, %xmm13            # a1 + a2
    vaddsd  %xmm12, %xmm13, %xmm13          # a1 + a2 + a3
    vdivsd  %xmm13, %xmm5,  %xmm5           # w1
    vdivsd  %xmm13, %xmm6,  %xmm6           # w2
    vdivsd  %xmm13, %xmm12, %xmm12          # w3
    # P1 = (2*s0 - 7*s1 + 11*s2)/6
    vmulsd  cst_two(%rip),    %xmm0, %xmm14
    vmulsd  cst_seven(%rip),  %xmm1, %xmm15
    vsubsd  %xmm15, %xmm14, %xmm14
    vmulsd  cst_eleven(%rip), %xmm2, %xmm15
    vaddsd  %xmm15, %xmm14, %xmm14
    vdivsd  cst_six(%rip), %xmm14, %xmm14
    # P2 = (-s1 + 5*s2 + 2*s3)/6
    vmulsd  cst_five(%rip), %xmm2, %xmm15
    vsubsd  %xmm1, %xmm15, %xmm15           # 5*s2 - s1
    vmulsd  cst_two(%rip),  %xmm3, %xmm13   # 2*s3   (xmm13 free)
    vaddsd  %xmm13, %xmm15, %xmm15
    vdivsd  cst_six(%rip), %xmm15, %xmm15
    # P3 = (2*s2 + 5*s3 - s4)/6
    vmulsd  cst_two(%rip),  %xmm2, %xmm11
    vmulsd  cst_five(%rip), %xmm3, %xmm13
    vaddsd  %xmm13, %xmm11, %xmm11
    vsubsd  %xmm4, %xmm11, %xmm11
    vdivsd  cst_six(%rip), %xmm11, %xmm11
    # r = w1*P1 + w2*P2 + w3*P3
    vmulsd  %xmm5,  %xmm14, %xmm14
    vmulsd  %xmm6,  %xmm15, %xmm15
    vmulsd  %xmm12, %xmm11, %xmm11
    vaddsd  %xmm15, %xmm14, %xmm14
    vaddsd  %xmm11, %xmm14, %xmm13          # r (xmm13)

    # ---- left face:  d = (0.3, 0.6, 0.1)
    vmulsd  cst_p3(%rip), %xmm7, %xmm5      # a1 = 0.3*c1
    vmulsd  cst_p6(%rip), %xmm8, %xmm6      # a2 = 0.6*c2
    vmulsd  cst_p1(%rip), %xmm9, %xmm12     # a3 = 0.1*c3
    vaddsd  %xmm6, %xmm5, %xmm14
    vaddsd  %xmm12, %xmm14, %xmm14          # a1 + a2 + a3
    vdivsd  %xmm14, %xmm5,  %xmm5           # w1
    vdivsd  %xmm14, %xmm6,  %xmm6           # w2
    vdivsd  %xmm14, %xmm12, %xmm12          # w3
    # P1 = (-s0 + 5*s1 + 2*s2)/6
    vmulsd  cst_five(%rip), %xmm1, %xmm15
    vsubsd  %xmm0, %xmm15, %xmm15           # 5*s1 - s0
    vmulsd  cst_two(%rip),  %xmm2, %xmm14   # 2*s2   (xmm14 free)
    vaddsd  %xmm14, %xmm15, %xmm15
    vdivsd  cst_six(%rip), %xmm15, %xmm15
    # P2 = (2*s1 + 5*s2 - s3)/6
    vmulsd  cst_two(%rip),  %xmm1, %xmm11
    vmulsd  cst_five(%rip), %xmm2, %xmm14
    vaddsd  %xmm14, %xmm11, %xmm11
    vsubsd  %xmm3, %xmm11, %xmm11
    vdivsd  cst_six(%rip), %xmm11, %xmm11
    # fold w1*P1 + w2*P2
    vmulsd  %xmm5, %xmm15, %xmm15
    vmulsd  %xmm6, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm15, %xmm15
    # P3 = (11*s2 - 7*s3 + 2*s4)/6
    vmulsd  cst_eleven(%rip), %xmm2, %xmm11
    vmulsd  cst_seven(%rip),  %xmm3, %xmm14
    vsubsd  %xmm14, %xmm11, %xmm11
    vmulsd  cst_two(%rip), %xmm4, %xmm14
    vaddsd  %xmm14, %xmm11, %xmm11
    vdivsd  cst_six(%rip), %xmm11, %xmm11
    vmulsd  %xmm12, %xmm11, %xmm11          # w3*P3
    vaddsd  %xmm11, %xmm15, %xmm15          # l (xmm15)

    # ---- flatten:  r <- f*r + (1-f)*s2 ;  l <- f*l + (1-f)*s2
    vmovsd  cst_one(%rip), %xmm5
    vsubsd  %xmm10, %xmm5, %xmm6            # 1 - f
    vmulsd  %xmm10, %xmm13, %xmm7           # f*r
    vmulsd  %xmm6,  %xmm2,  %xmm8           # (1-f)*s2
    vaddsd  %xmm8,  %xmm7,  %xmm7           # r'
    vmulsd  %xmm10, %xmm15, %xmm0           # f*l
    vmulsd  %xmm6,  %xmm2,  %xmm9           # (1-f)*s2
    vaddsd  %xmm9,  %xmm0,  %xmm0           # l'

    # ---- limiter: if (r'-s2)*(s2-l') <= 0 then r' = l' = s2
    vsubsd  %xmm2, %xmm7, %xmm3             # r' - s2
    vsubsd  %xmm0, %xmm2, %xmm4             # s2 - l'
    vmulsd  %xmm4, %xmm3, %xmm3
    vcomisd cst_zero(%rip), %xmm3
    jbe     .Lflat
    vmovsd  %xmm7, (%r8,%r9)                # qp[7*i+v] = r
    vmovsd  %xmm0, (%rcx,%r9)               # qm[7*i+v] = l
    jmp     .Lstored
.Lflat:
    vmovsd  %xmm2, (%r8,%r9)
    vmovsd  %xmm2, (%rcx,%r9)
.Lstored:
    addq    $8, %r9
    cmpq    $56, %r9
    jl      .Lvar                           # 7 variables per cell

    # ---- clamp density (v0) and pressure (v4) in qm and qp of cell i
    vmovsd  (%r8), %xmm0
    vmaxsd  128(%rsp), %xmm0, %xmm0         # max(density, smalldens)
    vmovsd  %xmm0, (%r8)
    vmovsd  32(%r8), %xmm0
    vmaxsd  136(%rsp), %xmm0, %xmm0         # max(pressure, smallpres)
    vmovsd  %xmm0, 32(%r8)
    vmovsd  (%rcx), %xmm0
    vmaxsd  128(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)
    vmovsd  32(%rcx), %xmm0
    vmaxsd  136(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, 32(%rcx)

    # ---- advance to next cell
    addq    $56, %rsi
    addq    $56, %rcx
    addq    $56, %r8
    decq    %rdi
    jnz     .Lcell

    vmovups 0(%rsp),  %xmm8
    vmovups 16(%rsp), %xmm9
    vmovups 32(%rsp), %xmm10
    vmovups 48(%rsp), %xmm11
    vmovups 64(%rsp), %xmm12
    vmovups 80(%rsp), %xmm13
    vmovups 96(%rsp), %xmm14
    vmovups 112(%rsp),%xmm15
    addq    $160, %rsp
    ret

    .size spark_weno, .-spark_weno

    .section .note.GNU-stack,"",@progbits
