    .text
    .globl ni_flattening
    .type   ni_flattening, @function

ni_flattening:
    // rdi = n, rsi = q, rdx = flat
    testq   %rdi, %rdi
    jle     .Ldone

    // p = q + 56*2 = cell 0
    leaq    112(%rsi), %rax             // p -> cell i (i = 0)
    xorq    %rcx, %rcx                  // i = 0

    // constants
    vmovsd  .LC_tiny(%rip),  %xmm8      // 1e-99
    vmovsd  .LC_one(%rip),   %xmm9      // 1.0
    vmovsd  .LC_a_num(%rip), %xmm10     // 0.85
    vmovsd  .LC_inv10(%rip), %xmm11     // 10.0
    vmovsd  .LC_f_num(%rip), %xmm12     // 0.75
    vmovsd  .LC_inv50(%rip), %xmm13     // 2.0
    vxorpd  %xmm14, %xmm14, %xmm14      // 0.0
    vmovsd  .LC_absmask(%rip), %xmm15   // 0x7fffffffffffffff

.Lloop:
    // dp = |P(i+1) - P(i-1)|
    vmovsd   88(%rax), %xmm0            // P(i+1) : 56 + 32
    vsubsd  -24(%rax), %xmm0, %xmm0     // P(i-1) : -56 + 32
    vandpd  %xmm15, %xmm0, %xmm0        // dp

    // dp2 = |P(i+2) - P(i-2)|
    vmovsd   144(%rax), %xmm1           // P(i+2) : 112 + 32
    vsubsd  -80(%rax), %xmm1, %xmm1     // P(i-2) : -112 + 32
    vandpd  %xmm15, %xmm1, %xmm1        // dp2

    // denom = max(dp2, 1e-99)
    vmaxsd  %xmm8, %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm2         // b = dp / denom

    // z = dp / (gamc(i) * P(i))
    vmovsd  40(%rax), %xmm3             // GAMC(i)
    vmulsd  32(%rax), %xmm3, %xmm3      // * PRES(i)
    vdivsd  %xmm3, %xmm0, %xmm3         // z

    // a = clamp((0.85 - b) * 10, 0, 1)
    vsubsd  %xmm2, %xmm10, %xmm4
    vmulsd  %xmm11, %xmm4, %xmm4
    vminsd  %xmm9,  %xmm4, %xmm4
    vmaxsd  %xmm14, %xmm4, %xmm4

    // f = 1.0 by default
    vmovapd %xmm9, %xmm5

    // branch: VELX(i+1) < VELX(i) ?
    vmovsd  64(%rax), %xmm6             // VELX(i+1) : 56 + 8
    vcomisd 8(%rax), %xmm6              // vs VELX(i)
    jae     .Lstore

    // fz = min((0.75 - z)*2, 1.0) ; f = max(a, fz)
    vsubsd  %xmm3,  %xmm12, %xmm7
    vmulsd  %xmm13, %xmm7, %xmm7
    vminsd  %xmm9,  %xmm7, %xmm7
    vmaxsd  %xmm7,  %xmm4, %xmm5

.Lstore:
    vminsd  %xmm9, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx,%rcx,8)

    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .align 8
.LC_absmask:
    .quad   0x7fffffffffffffff
.LC_tiny:
    .double 1e-99
.LC_one:
    .double 1.0
.LC_a_num:
    .double 0.85
.LC_inv10:
    .double 10.0
.LC_f_num:
    .double 0.75
.LC_inv50:
    .double 2.0
