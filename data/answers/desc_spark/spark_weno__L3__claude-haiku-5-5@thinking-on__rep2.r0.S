/*
 * spark_weno: fifth-order WENO-Z face reconstruction (SSE2 scalar).
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp);
 *
 * Arguments: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres,
 *            rcx=qm, r8=qp
 *
 * Register use inside the loops:
 *   r12 = cell index i
 *   r13 = n
 *   r14 = &q[7*i]        (stencil start: cell i-2)
 *   r15 = &flat[i]
 *   rbx = &qm[7*i]
 *   rbp = &qp[7*i]
 *   r11 = variable index v (0..6)
 */

    .text
    .globl spark_weno
    .type spark_weno, @function
spark_weno:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $16, %rsp
    movsd %xmm0, 0(%rsp)            # smalldens
    movsd %xmm1, 8(%rsp)            # smallpres

    mov  %rdi, %r13                 # n
    test %r13, %r13
    jle  .Ldone

    mov  %rsi, %r14                 # q, cell i-2 of cell 0
    mov  %rdx, %r15                 # flat
    mov  %rcx, %rbx                 # qm
    mov  %r8,  %rbp                 # qp
    xor  %r12d, %r12d               # i = 0

.Lcell:
    xor  %r11d, %r11d               # v = 0

.Lvar:
    # ---- load stencil s0..s4 ----
    movsd   (%r14,%r11,8), %xmm2        # s0
    movsd  56(%r14,%r11,8), %xmm3       # s1
    movsd 112(%r14,%r11,8), %xmm4       # s2
    movsd 168(%r14,%r11,8), %xmm5       # s3
    movsd 224(%r14,%r11,8), %xmm6       # s4

    # ---- b1 -> xmm11 ----
    # A1 = s0 - 2 s1 + s2  (xmm7)
    movapd %xmm3, %xmm8
    addsd  %xmm3, %xmm8                 # 2 s1
    movapd %xmm2, %xmm7
    subsd  %xmm8, %xmm7
    addsd  %xmm4, %xmm7
    # B1 = s0 - 4 s1 + 3 s2 (xmm10)
    movapd %xmm3, %xmm8
    mulsd  .Lk4(%rip), %xmm8            # 4 s1
    movapd %xmm4, %xmm9
    mulsd  .Lk3(%rip), %xmm9            # 3 s2
    movapd %xmm2, %xmm10
    subsd  %xmm8, %xmm10
    addsd  %xmm9, %xmm10
    # b1 = 13/12 A1^2 + 1/4 B1^2
    movapd %xmm7, %xmm11
    mulsd  %xmm7, %xmm11
    mulsd  .Lk13_12(%rip), %xmm11
    movapd %xmm10, %xmm12
    mulsd  %xmm10, %xmm12
    mulsd  .Lk025(%rip), %xmm12
    addsd  %xmm12, %xmm11

    # ---- b2 -> xmm12 ----
    # A2 = s1 - 2 s2 + s3 (xmm7)
    movapd %xmm4, %xmm8
    addsd  %xmm4, %xmm8                 # 2 s2
    movapd %xmm3, %xmm7
    subsd  %xmm8, %xmm7
    addsd  %xmm5, %xmm7
    # B2 = s1 - s3 (xmm10)
    movapd %xmm3, %xmm10
    subsd  %xmm5, %xmm10
    # b2
    movapd %xmm7, %xmm12
    mulsd  %xmm7, %xmm12
    mulsd  .Lk13_12(%rip), %xmm12
    movapd %xmm10, %xmm13
    mulsd  %xmm10, %xmm13
    mulsd  .Lk025(%rip), %xmm13
    addsd  %xmm13, %xmm12

    # ---- b3 -> xmm13 ----
    # A3 = s2 - 2 s3 + s4 (xmm7)
    movapd %xmm5, %xmm8
    addsd  %xmm5, %xmm8                 # 2 s3
    movapd %xmm4, %xmm7
    subsd  %xmm8, %xmm7
    addsd  %xmm6, %xmm7
    # B3 = 3 s2 - 4 s3 + s4 (xmm10)
    movapd %xmm4, %xmm10
    mulsd  .Lk3(%rip), %xmm10
    movapd %xmm5, %xmm8
    mulsd  .Lk4(%rip), %xmm8
    subsd  %xmm8, %xmm10
    addsd  %xmm6, %xmm10
    # b3
    movapd %xmm7, %xmm13
    mulsd  %xmm7, %xmm13
    mulsd  .Lk13_12(%rip), %xmm13
    movapd %xmm10, %xmm14
    mulsd  %xmm10, %xmm14
    mulsd  .Lk025(%rip), %xmm14
    addsd  %xmm14, %xmm13

    # ---- tau = |b1 - b3| -> xmm15 ----
    movapd %xmm11, %xmm15
    subsd  %xmm13, %xmm15
    andpd  .Labsmask(%rip), %xmm15

    # ---- c1 -> xmm8, c2 -> xmm9, c3 -> xmm10 ----
    movapd %xmm11, %xmm7
    addsd  .Leps(%rip), %xmm7
    movapd %xmm15, %xmm8
    divsd  %xmm7, %xmm8
    addsd  .Lk1(%rip), %xmm8

    movapd %xmm12, %xmm7
    addsd  .Leps(%rip), %xmm7
    movapd %xmm15, %xmm9
    divsd  %xmm7, %xmm9
    addsd  .Lk1(%rip), %xmm9

    movapd %xmm13, %xmm7
    addsd  .Leps(%rip), %xmm7
    movapd %xmm15, %xmm10
    divsd  %xmm7, %xmm10
    addsd  .Lk1(%rip), %xmm10

    # ---- right face ----
    # weights: wr1=0.1c1 (xmm11), wr2=0.6c2 (xmm12), wr3=0.3c3 (xmm13)
    movapd %xmm8, %xmm11
    mulsd  .Lk01(%rip), %xmm11
    movapd %xmm9, %xmm12
    mulsd  .Lk06(%rip), %xmm12
    movapd %xmm10, %xmm13
    mulsd  .Lk03(%rip), %xmm13
    movapd %xmm11, %xmm14
    addsd  %xmm12, %xmm14
    addsd  %xmm13, %xmm14               # SR (xmm14)

    # r1 = (2 s0 - 7 s1 + 11 s2)/6
    movapd %xmm2, %xmm15
    addsd  %xmm2, %xmm15                # 2 s0
    movapd %xmm3, %xmm7
    mulsd  .Lk7(%rip), %xmm7            # 7 s1
    subsd  %xmm7, %xmm15
    movapd %xmm4, %xmm7
    mulsd  .Lk11(%rip), %xmm7           # 11 s2
    addsd  %xmm7, %xmm15
    divsd  .Lk6(%rip), %xmm15
    mulsd  %xmm11, %xmm15
    movapd %xmm15, %xmm0                # acc = wr1*r1

    # r2 = (-s1 + 5 s2 + 2 s3)/6
    movapd %xmm4, %xmm15
    mulsd  .Lk5(%rip), %xmm15           # 5 s2
    subsd  %xmm3, %xmm15                # - s1
    movapd %xmm5, %xmm7
    addsd  %xmm5, %xmm7                 # 2 s3
    addsd  %xmm7, %xmm15
    divsd  .Lk6(%rip), %xmm15
    mulsd  %xmm12, %xmm15
    addsd  %xmm15, %xmm0

    # r3 = (2 s2 + 5 s3 - s4)/6
    movapd %xmm4, %xmm15
    addsd  %xmm4, %xmm15                # 2 s2
    movapd %xmm5, %xmm7
    mulsd  .Lk5(%rip), %xmm7            # 5 s3
    addsd  %xmm7, %xmm15
    subsd  %xmm6, %xmm15                # - s4
    divsd  .Lk6(%rip), %xmm15
    mulsd  %xmm13, %xmm15
    addsd  %xmm15, %xmm0

    divsd  %xmm14, %xmm0                # R (raw)

    # ---- left face ----
    # weights: wl1=0.3c1 (xmm11), wl2=0.6c2 (xmm12), wl3=0.1c3 (xmm13)
    movapd %xmm8, %xmm11
    mulsd  .Lk03(%rip), %xmm11
    movapd %xmm9, %xmm12
    mulsd  .Lk06(%rip), %xmm12
    movapd %xmm10, %xmm13
    mulsd  .Lk01(%rip), %xmm13
    movapd %xmm11, %xmm14
    addsd  %xmm12, %xmm14
    addsd  %xmm13, %xmm14               # SL (xmm14)

    # l1 = (-s0 + 5 s1 + 2 s2)/6
    movapd %xmm3, %xmm15
    mulsd  .Lk5(%rip), %xmm15           # 5 s1
    movapd %xmm4, %xmm7
    addsd  %xmm4, %xmm7                 # 2 s2
    addsd  %xmm7, %xmm15
    subsd  %xmm2, %xmm15                # - s0
    divsd  .Lk6(%rip), %xmm15
    mulsd  %xmm11, %xmm15
    movapd %xmm15, %xmm1                # acc = wl1*l1

    # l2 = (2 s1 + 5 s2 - s3)/6
    movapd %xmm3, %xmm15
    addsd  %xmm3, %xmm15                # 2 s1
    movapd %xmm4, %xmm7
    mulsd  .Lk5(%rip), %xmm7            # 5 s2
    addsd  %xmm7, %xmm15
    subsd  %xmm5, %xmm15                # - s3
    divsd  .Lk6(%rip), %xmm15
    mulsd  %xmm12, %xmm15
    addsd  %xmm15, %xmm1

    # l3 = (11 s2 - 7 s3 + 2 s4)/6
    movapd %xmm4, %xmm15
    mulsd  .Lk11(%rip), %xmm15          # 11 s2
    movapd %xmm5, %xmm7
    mulsd  .Lk7(%rip), %xmm7            # 7 s3
    subsd  %xmm7, %xmm15
    movapd %xmm6, %xmm7
    addsd  %xmm6, %xmm7                 # 2 s4
    addsd  %xmm7, %xmm15
    divsd  .Lk6(%rip), %xmm15
    mulsd  %xmm13, %xmm15
    addsd  %xmm15, %xmm1

    divsd  %xmm14, %xmm1                # L (raw)

    # ---- flat mix: face = f*face + (1-f)*s2 ----
    movsd  (%r15), %xmm14               # f = flat[i]
    movsd  .Lk1(%rip), %xmm15
    subsd  %xmm14, %xmm15               # 1 - f
    mulsd  %xmm14, %xmm0
    movapd %xmm4, %xmm7
    mulsd  %xmm15, %xmm7
    addsd  %xmm7, %xmm0                 # R
    mulsd  %xmm14, %xmm1
    movapd %xmm4, %xmm7
    mulsd  %xmm15, %xmm7
    addsd  %xmm7, %xmm1                 # L

    # ---- monotonicity: if (R - s2)*(s2 - L) <= 0, R = L = s2 ----
    movapd %xmm0, %xmm7
    subsd  %xmm4, %xmm7                 # R - s2
    movapd %xmm4, %xmm8
    subsd  %xmm1, %xmm8                 # s2 - L
    mulsd  %xmm8, %xmm7
    xorpd  %xmm9, %xmm9
    ucomisd %xmm9, %xmm7                # flags from xmm7 vs 0
    ja     .Lmono_ok
    movapd %xmm4, %xmm0
    movapd %xmm4, %xmm1
.Lmono_ok:

    # ---- store qm[7i+v] = L, qp[7i+v] = R ----
    movsd  %xmm1, (%rbx,%r11,8)
    movsd  %xmm0, (%rbp,%r11,8)

    inc  %r11
    cmp  $7, %r11
    jb   .Lvar

    # ---- density (v=0) and pressure (v=4) floors on both faces ----
    movsd   0(%rsp), %xmm2              # smalldens
    movsd   8(%rsp), %xmm3              # smallpres

    movsd   0(%rbx), %xmm4
    maxsd   %xmm2, %xmm4
    movsd   %xmm4, 0(%rbx)
    movsd   0(%rbp), %xmm4
    maxsd   %xmm2, %xmm4
    movsd   %xmm4, 0(%rbp)

    movsd  32(%rbx), %xmm4
    maxsd   %xmm3, %xmm4
    movsd  %xmm4, 32(%rbx)
    movsd  32(%rbp), %xmm4
    maxsd   %xmm3, %xmm4
    movsd  %xmm4, 32(%rbp)

    # ---- advance to next cell ----
    add  $56, %r14
    add  $8,  %r15
    add  $56, %rbx
    add  $56, %rbp
    inc  %r12
    cmp  %r13, %r12
    jb   .Lcell

.Ldone:
    add  $16, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size spark_weno, .-spark_weno

    .section .rodata
    .p2align 4
.Labsmask:
    .quad 0x7fffffffffffffff, 0
.Lk1:
    .double 1.0
.Lk3:
    .double 3.0
.Lk4:
    .double 4.0
.Lk5:
    .double 5.0
.Lk6:
    .double 6.0
.Lk7:
    .double 7.0
.Lk11:
    .double 11.0
.Lk13_12:
    .double 1.0833333333333333
.Lk025:
    .double 0.25
.Leps:
    .double 1e-36
.Lk01:
    .double 0.1
.Lk03:
    .double 0.3
.Lk06:
    .double 0.6

    .section .note.GNU-stack,"",@progbits
