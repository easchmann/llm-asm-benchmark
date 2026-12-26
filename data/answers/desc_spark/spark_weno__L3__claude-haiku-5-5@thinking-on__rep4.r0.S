/*
 * void spark_weno(long n, const double *q, const double *flat,
 *                  double smalldens, double smallpres,
 *                  double *qm, double *qp)
 *
 * System V AMD64:
 *   rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
 *   rcx = qm, r8 = qp
 *
 * Register usage inside the loops:
 *   r9  = cell index i
 *   r14 = 56*i  (byte offset of cell i in qm/qp, and of cell i-2 in q)
 *   r13 = 56*i + 8*v (byte offset of variable v of cell i)
 *   r11 = variable counter (7 down to 0)
 */

        .section .note.GNU-stack,"",@progbits

        .text

/* FLOOR base, off, slot
 * if (base[off + 56*i] < floor) base[off + 56*i] = floor
 * floor value is read from the stack slot.
 */
        .macro FLOOR base, off, slot
        movsd   \off(\base,%r14), %xmm2
        movsd   \slot(%rsp), %xmm3
        ucomisd %xmm3, %xmm2
        jae     1f
        movsd   %xmm3, \off(\base,%r14)
1:
        .endm

        .globl  spark_weno
        .type   spark_weno, @function
spark_weno:
        pushq   %r13
        pushq   %r14
        subq    $64, %rsp
        /* scratch: 0 b1, 8 b2, 16 b3, 24 c1, 32 c2, 40 c3,
           48 smalldens, 56 smallpres */
        movsd   %xmm0, 48(%rsp)
        movsd   %xmm1, 56(%rsp)

        testq   %rdi, %rdi
        jle     .Lret

        xorq    %r9, %r9
        xorq    %r14, %r14

.Lcell:
        movq    %r14, %r13
        movq    $7, %r11

.Lvar:
        /* stencil s0..s4 = cells i-2..i+2 of this variable */
        movsd   0(%rsi,%r13), %xmm8      # s0
        movsd   56(%rsi,%r13), %xmm9     # s1
        movsd   112(%rsi,%r13), %xmm10   # s2
        movsd   168(%rsi,%r13), %xmm11   # s3
        movsd   224(%rsi,%r13), %xmm12   # s4

        /* ---- b1 = 13/12 (s0-2s1+s2)^2 + 1/4 (s0-4s1+3s2)^2 ---- */
        movapd  %xmm9, %xmm1
        addsd   %xmm1, %xmm1             # 2*s1
        movapd  %xmm8, %xmm0
        subsd   %xmm1, %xmm0
        addsd   %xmm10, %xmm0            # A1 = s0-2s1+s2
        movapd  %xmm9, %xmm1
        mulsd   C4(%rip), %xmm1          # 4*s1
        movapd  %xmm10, %xmm2
        mulsd   C3(%rip), %xmm2          # 3*s2
        movapd  %xmm8, %xmm3
        subsd   %xmm1, %xmm3
        addsd   %xmm2, %xmm3             # B1 = s0-4s1+3s2
        mulsd   %xmm0, %xmm0
        mulsd   C13(%rip), %xmm0
        mulsd   %xmm3, %xmm3
        mulsd   C025(%rip), %xmm3
        addsd   %xmm3, %xmm0             # b1
        movsd   %xmm0, 0(%rsp)

        /* ---- b2 = 13/12 (s1-2s2+s3)^2 + 1/4 (s1-s3)^2 ---- */
        movapd  %xmm10, %xmm0
        addsd   %xmm0, %xmm0             # 2*s2
        movapd  %xmm9, %xmm1
        subsd   %xmm0, %xmm1
        addsd   %xmm11, %xmm1            # A2
        movapd  %xmm9, %xmm2
        subsd   %xmm11, %xmm2            # B2 = s1-s3
        mulsd   %xmm1, %xmm1
        mulsd   C13(%rip), %xmm1
        mulsd   %xmm2, %xmm2
        mulsd   C025(%rip), %xmm2
        addsd   %xmm2, %xmm1             # b2
        movsd   %xmm1, 8(%rsp)

        /* ---- b3 = 13/12 (s2-2s3+s4)^2 + 1/4 (3s2-4s3+s4)^2 ---- */
        movapd  %xmm11, %xmm0
        addsd   %xmm0, %xmm0             # 2*s3
        movapd  %xmm10, %xmm2
        subsd   %xmm0, %xmm2
        addsd   %xmm12, %xmm2            # A3
        movapd  %xmm10, %xmm3
        mulsd   C3(%rip), %xmm3          # 3*s2
        movapd  %xmm11, %xmm0
        mulsd   C4(%rip), %xmm0          # 4*s3
        subsd   %xmm0, %xmm3
        addsd   %xmm12, %xmm3            # B3
        mulsd   %xmm2, %xmm2
        mulsd   C13(%rip), %xmm2
        mulsd   %xmm3, %xmm3
        mulsd   C025(%rip), %xmm3
        addsd   %xmm3, %xmm2             # b3
        movsd   %xmm2, 16(%rsp)

        /* ---- tau = |b1 - b3| ---- */
        movsd   0(%rsp), %xmm3
        subsd   %xmm2, %xmm3
        movq    %xmm3, %rax
        btrq    $63, %rax
        movq    %rax, %xmm3              # tau

        /* ---- c_k = 1 + tau / (b_k + 1e-36) ---- */
        movsd   0(%rsp), %xmm4
        addsd   EPS(%rip), %xmm4
        movapd  %xmm3, %xmm5
        divsd   %xmm4, %xmm5
        addsd   C1(%rip), %xmm5          # c1
        movsd   %xmm5, 24(%rsp)

        movsd   8(%rsp), %xmm4
        addsd   EPS(%rip), %xmm4
        movapd  %xmm3, %xmm6
        divsd   %xmm4, %xmm6
        addsd   C1(%rip), %xmm6          # c2
        movsd   %xmm6, 32(%rsp)

        movsd   16(%rsp), %xmm4
        addsd   EPS(%rip), %xmm4
        movapd  %xmm3, %xmm7
        divsd   %xmm4, %xmm7
        addsd   C1(%rip), %xmm7          # c3
        movsd   %xmm7, 40(%rsp)

        /* ---- right face (qp) ---- */
        movapd  %xmm5, %xmm13
        mulsd   C01(%rip), %xmm13        # wr1 = 0.1 c1
        movapd  %xmm6, %xmm14
        mulsd   C06(%rip), %xmm14        # wr2 = 0.6 c2
        movapd  %xmm7, %xmm15
        mulsd   C03(%rip), %xmm15        # wr3 = 0.3 c3
        movapd  %xmm13, %xmm0
        addsd   %xmm14, %xmm0
        addsd   %xmm15, %xmm0            # sumR

        /* R0 = (2s0 - 7s1 + 11s2)/6 */
        movapd  %xmm8, %xmm1
        addsd   %xmm1, %xmm1
        movapd  %xmm9, %xmm2
        mulsd   C7(%rip), %xmm2
        movapd  %xmm10, %xmm3
        mulsd   C11(%rip), %xmm3
        subsd   %xmm2, %xmm1
        addsd   %xmm3, %xmm1
        divsd   C6(%rip), %xmm1

        /* R1 = (-s1 + 5s2 + 2s3)/6 */
        movapd  %xmm10, %xmm2
        mulsd   C5(%rip), %xmm2
        movapd  %xmm11, %xmm3
        addsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        subsd   %xmm9, %xmm2
        divsd   C6(%rip), %xmm2

        /* R2 = (2s2 + 5s3 - s4)/6 */
        movapd  %xmm10, %xmm3
        addsd   %xmm3, %xmm3
        movapd  %xmm11, %xmm4
        mulsd   C5(%rip), %xmm4
        addsd   %xmm4, %xmm3
        subsd   %xmm12, %xmm3
        divsd   C6(%rip), %xmm3

        mulsd   %xmm13, %xmm1
        mulsd   %xmm14, %xmm2
        mulsd   %xmm15, %xmm3
        addsd   %xmm2, %xmm1
        addsd   %xmm3, %xmm1
        divsd   %xmm0, %xmm1             # qR

        /* qR = flat*qR + (1-flat)*s2 */
        movsd   (%rdx,%r9,8), %xmm4      # flat[i]
        movsd   C1(%rip), %xmm5
        subsd   %xmm4, %xmm5             # 1 - flat
        mulsd   %xmm4, %xmm1
        mulsd   %xmm10, %xmm5
        addsd   %xmm5, %xmm1
        movsd   %xmm1, (%r8,%r13)

        /* ---- left face (qm) ---- */
        movsd   24(%rsp), %xmm13
        mulsd   C03(%rip), %xmm13        # wl1 = 0.3 c1
        movsd   32(%rsp), %xmm14
        mulsd   C06(%rip), %xmm14        # wl2 = 0.6 c2
        movsd   40(%rsp), %xmm15
        mulsd   C01(%rip), %xmm15        # wl3 = 0.1 c3
        movapd  %xmm13, %xmm0
        addsd   %xmm14, %xmm0
        addsd   %xmm15, %xmm0            # sumL

        /* L0 = (-s0 + 5s1 + 2s2)/6 */
        movapd  %xmm9, %xmm1
        mulsd   C5(%rip), %xmm1
        movapd  %xmm10, %xmm2
        addsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        subsd   %xmm8, %xmm1
        divsd   C6(%rip), %xmm1

        /* L1 = (2s1 + 5s2 - s3)/6 */
        movapd  %xmm9, %xmm2
        addsd   %xmm2, %xmm2
        movapd  %xmm10, %xmm3
        mulsd   C5(%rip), %xmm3
        addsd   %xmm3, %xmm2
        subsd   %xmm11, %xmm2
        divsd   C6(%rip), %xmm2

        /* L2 = (11s2 - 7s3 + 2s4)/6 */
        movapd  %xmm10, %xmm3
        mulsd   C11(%rip), %xmm3
        movapd  %xmm11, %xmm4
        mulsd   C7(%rip), %xmm4
        movapd  %xmm12, %xmm5
        addsd   %xmm5, %xmm5
        subsd   %xmm4, %xmm3
        addsd   %xmm5, %xmm3
        divsd   C6(%rip), %xmm3

        mulsd   %xmm13, %xmm1
        mulsd   %xmm14, %xmm2
        mulsd   %xmm15, %xmm3
        addsd   %xmm2, %xmm1
        addsd   %xmm3, %xmm1
        divsd   %xmm0, %xmm1             # qL

        /* qL = flat*qL + (1-flat)*s2 */
        movsd   (%rdx,%r9,8), %xmm4
        movsd   C1(%rip), %xmm5
        subsd   %xmm4, %xmm5
        mulsd   %xmm4, %xmm1
        mulsd   %xmm10, %xmm5
        addsd   %xmm5, %xmm1
        movsd   %xmm1, (%rcx,%r13)

        /* ---- monotonicity check: if (qR-s2)*(s2-qL) <= 0, both = s2 ---- */
        movsd   (%r8,%r13), %xmm1
        subsd   %xmm10, %xmm1            # qR - s2
        movapd  %xmm10, %xmm2
        subsd   (%rcx,%r13), %xmm2       # s2 - qL
        mulsd   %xmm2, %xmm1
        xorpd   %xmm3, %xmm3
        ucomisd %xmm3, %xmm1
        ja      2f
        movsd   %xmm10, (%r8,%r13)
        movsd   %xmm10, (%rcx,%r13)
2:
        addq    $8, %r13
        decq    %r11
        jnz     .Lvar

        /* density and pressure floors for both faces of cell i */
        FLOOR   %rcx, 0, 48              # qm density  >= smalldens
        FLOOR   %rcx, 32, 56             # qm pressure >= smallpres
        FLOOR   %r8, 0, 48               # qp density  >= smalldens
        FLOOR   %r8, 32, 56              # qp pressure >= smallpres

        addq    $56, %r14
        incq    %r9
        cmpq    %rdi, %r9
        jl      .Lcell

.Lret:
        addq    $64, %rsp
        popq    %r14
        popq    %r13
        ret

        .size   spark_weno, .-spark_weno

        .section .rodata
        .align  8
C1:     .double 1.0
C3:     .double 3.0
C4:     .double 4.0
C5:     .double 5.0
C6:     .double 6.0
C7:     .double 7.0
C11:    .double 11.0
C13:    .double 1.0833333333333333       # 13/12
C025:   .double 0.25
C01:    .double 0.1
C03:    .double 0.3
C06:    .double 0.6
EPS:    .double 1e-36
