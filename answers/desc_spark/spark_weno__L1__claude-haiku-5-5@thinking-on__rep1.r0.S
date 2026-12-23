/* spark_weno: WENO-style face reconstruction (scalar SSE2, x86-64 SysV, GNU as) */

    .text
    .globl spark_weno
    .type spark_weno, @function

/*
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
 * rcx = qm, r8 = qp
 *
 * Register use (callee-saved, preserved via push/pop):
 *   rbp = q + 56*i       (stencil base of cell i; s0 is at offset 0)
 *   r12 = cells remaining
 *   r14 = flat pointer
 *   r15 = qm + 56*i
 *   rbx = qp + 56*i
 * r11 = 8*v (variable offset within cell), rax = scratch
 *
 * Stack frame (96 bytes):
 *   0 b1, 8 b2, 16 b3, 24 tau, 32 c1, 40 c2, 48 c3,
 *   56 f, 64 1-f, 72 smalldens, 80 smallpres, 88 r (saved across left face)
 */
spark_weno:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r14
    push    %r15
    sub     $96, %rsp

    movsd   %xmm0, 72(%rsp)         # smalldens
    movsd   %xmm1, 80(%rsp)         # smallpres

    mov     %rdi, %r12              # n
    mov     %rsi, %rbp              # q (cell i = -2 at i=0 -> s0 of cell 0)
    mov     %rdx, %r14              # flat
    mov     %rcx, %r15              # qm
    mov     %r8,  %rbx              # qp

    test    %r12, %r12
    jle     .Ldone

.Lcell:
    /* f and 1-f for this cell */
    movsd   (%r14), %xmm0
    movsd   %xmm0, 56(%rsp)
    movsd   K1(%rip), %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, 64(%rsp)

    xor     %r11, %r11              # v byte offset = 0

.Lvar:
    /* stencil: s0..s4 */
    movsd   (%rbp,%r11), %xmm0          # s0 = cell i-2
    movsd   56(%rbp,%r11), %xmm1        # s1 = cell i-1
    movsd   112(%rbp,%r11), %xmm2       # s2 = cell i
    movsd   168(%rbp,%r11), %xmm3       # s3 = cell i+1
    movsd   224(%rbp,%r11), %xmm4       # s4 = cell i+2

    /* ---- smoothness indicator b1 ---- */
    movapd  %xmm1, %xmm5
    addsd   %xmm1, %xmm5                # 2 s1
    movapd  %xmm0, %xmm6
    subsd   %xmm5, %xmm6                # s0 - 2 s1
    addsd   %xmm2, %xmm6                # s0 - 2 s1 + s2
    mulsd   %xmm6, %xmm6
    mulsd   K1312(%rip), %xmm6          # 13/12 * (..)^2
    movapd  %xmm1, %xmm5
    addsd   %xmm1, %xmm5                # 2 s1
    addsd   %xmm5, %xmm5                # 4 s1
    movapd  %xmm0, %xmm7
    subsd   %xmm5, %xmm7                # s0 - 4 s1
    movapd  %xmm2, %xmm5
    addsd   %xmm2, %xmm5                # 2 s2
    addsd   %xmm2, %xmm5                # 3 s2
    addsd   %xmm5, %xmm7                # s0 - 4 s1 + 3 s2
    mulsd   %xmm7, %xmm7
    mulsd   K025(%rip), %xmm7           # 1/4 * (..)^2
    addsd   %xmm7, %xmm6
    movsd   %xmm6, 0(%rsp)              # b1

    /* ---- smoothness indicator b2 ---- */
    movapd  %xmm2, %xmm5
    addsd   %xmm2, %xmm5                # 2 s2
    movapd  %xmm1, %xmm6
    subsd   %xmm5, %xmm6                # s1 - 2 s2
    addsd   %xmm3, %xmm6                # s1 - 2 s2 + s3
    mulsd   %xmm6, %xmm6
    mulsd   K1312(%rip), %xmm6
    movapd  %xmm1, %xmm7
    subsd   %xmm3, %xmm7                # s1 - s3
    mulsd   %xmm7, %xmm7
    mulsd   K025(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, 8(%rsp)              # b2

    /* ---- smoothness indicator b3 ---- */
    movapd  %xmm3, %xmm5
    addsd   %xmm3, %xmm5                # 2 s3
    movapd  %xmm2, %xmm6
    subsd   %xmm5, %xmm6                # s2 - 2 s3
    addsd   %xmm4, %xmm6                # s2 - 2 s3 + s4
    mulsd   %xmm6, %xmm6
    mulsd   K1312(%rip), %xmm6
    movapd  %xmm2, %xmm7
    addsd   %xmm2, %xmm7                # 2 s2
    addsd   %xmm2, %xmm7                # 3 s2
    movapd  %xmm3, %xmm5
    addsd   %xmm3, %xmm5                # 2 s3
    addsd   %xmm5, %xmm5                # 4 s3
    subsd   %xmm5, %xmm7                # 3 s2 - 4 s3
    addsd   %xmm4, %xmm7                # 3 s2 - 4 s3 + s4
    mulsd   %xmm7, %xmm7
    mulsd   K025(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, 16(%rsp)             # b3

    /* ---- tau = |b1 - b3| (clear sign bit) ---- */
    movsd   0(%rsp), %xmm5
    subsd   16(%rsp), %xmm5
    movq    %xmm5, %rax
    btrq    $63, %rax
    movq    %rax, %xmm5
    movsd   %xmm5, 24(%rsp)

    /* ---- c_k = 1 + tau / (b_k + 1e-36) ---- */
    movsd   24(%rsp), %xmm5             # tau
    movsd   0(%rsp), %xmm6
    addsd   EPS(%rip), %xmm6
    movapd  %xmm5, %xmm7
    divsd   %xmm6, %xmm7
    addsd   K1(%rip), %xmm7
    movsd   %xmm7, 32(%rsp)             # c1

    movsd   24(%rsp), %xmm5
    movsd   8(%rsp), %xmm6
    addsd   EPS(%rip), %xmm6
    movapd  %xmm5, %xmm7
    divsd   %xmm6, %xmm7
    addsd   K1(%rip), %xmm7
    movsd   %xmm7, 40(%rsp)             # c2

    movsd   24(%rsp), %xmm5
    movsd   16(%rsp), %xmm6
    addsd   EPS(%rip), %xmm6
    movapd  %xmm5, %xmm7
    divsd   %xmm6, %xmm7
    addsd   K1(%rip), %xmm7
    movsd   %xmm7, 48(%rsp)             # c3

    /* ================= right face (d = 0.1, 0.6, 0.3) ================= */
    movsd   32(%rsp), %xmm8
    mulsd   D1(%rip), %xmm8             # a1
    movsd   40(%rsp), %xmm9
    mulsd   D6(%rip), %xmm9             # a2
    movsd   48(%rsp), %xmm10
    mulsd   D3(%rip), %xmm10            # a3
    movapd  %xmm8, %xmm11
    addsd   %xmm9, %xmm11
    addsd   %xmm10, %xmm11              # S = a1 + a2 + a3
    divsd   %xmm11, %xmm8               # w1
    divsd   %xmm11, %xmm9               # w2
    divsd   %xmm11, %xmm10              # w3

    /* P1R = (2 s0 - 7 s1 + 11 s2) / 6 ; times w1 */
    movapd  %xmm0, %xmm12
    addsd   %xmm0, %xmm12               # 2 s0
    movapd  %xmm1, %xmm13
    mulsd   K7(%rip), %xmm13            # 7 s1
    subsd   %xmm13, %xmm12
    movapd  %xmm2, %xmm13
    mulsd   K11(%rip), %xmm13           # 11 s2
    addsd   %xmm13, %xmm12
    divsd   K6(%rip), %xmm12
    mulsd   %xmm8, %xmm12

    /* P2R = (-s1 + 5 s2 + 2 s3) / 6 ; times w2 */
    movapd  %xmm2, %xmm13
    mulsd   K5(%rip), %xmm13            # 5 s2
    movapd  %xmm3, %xmm14
    addsd   %xmm3, %xmm14               # 2 s3
    addsd   %xmm14, %xmm13
    subsd   %xmm1, %xmm13               # - s1
    divsd   K6(%rip), %xmm13
    mulsd   %xmm9, %xmm13

    /* P3R = (2 s2 + 5 s3 - s4) / 6 ; times w3 */
    movapd  %xmm2, %xmm14
    addsd   %xmm2, %xmm14               # 2 s2
    movapd  %xmm3, %xmm15
    mulsd   K5(%rip), %xmm15            # 5 s3
    addsd   %xmm15, %xmm14
    subsd   %xmm4, %xmm14               # - s4
    divsd   K6(%rip), %xmm14
    mulsd   %xmm10, %xmm14

    addsd   %xmm13, %xmm12
    addsd   %xmm14, %xmm12              # r_hat

    /* r = f*r + (1-f)*s2 */
    mulsd   56(%rsp), %xmm12
    movsd   64(%rsp), %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm12
    movsd   %xmm12, 88(%rsp)            # save r

    /* ================= left face (d = 0.3, 0.6, 0.1) ================= */
    movsd   32(%rsp), %xmm8
    mulsd   D3(%rip), %xmm8             # a1
    movsd   40(%rsp), %xmm9
    mulsd   D6(%rip), %xmm9             # a2
    movsd   48(%rsp), %xmm10
    mulsd   D1(%rip), %xmm10            # a3
    movapd  %xmm8, %xmm11
    addsd   %xmm9, %xmm11
    addsd   %xmm10, %xmm11              # S
    divsd   %xmm11, %xmm8
    divsd   %xmm11, %xmm9
    divsd   %xmm11, %xmm10

    /* P1L = (-s0 + 5 s1 + 2 s2) / 6 ; times w1 */
    movapd  %xmm1, %xmm12
    mulsd   K5(%rip), %xmm12            # 5 s1
    movapd  %xmm2, %xmm13
    addsd   %xmm2, %xmm13               # 2 s2
    addsd   %xmm13, %xmm12
    subsd   %xmm0, %xmm12               # - s0
    divsd   K6(%rip), %xmm12
    mulsd   %xmm8, %xmm12

    /* P2L = (2 s1 + 5 s2 - s3) / 6 ; times w2 */
    movapd  %xmm1, %xmm13
    addsd   %xmm1, %xmm13               # 2 s1
    movapd  %xmm2, %xmm14
    mulsd   K5(%rip), %xmm14            # 5 s2
    addsd   %xmm14, %xmm13
    subsd   %xmm3, %xmm13               # - s3
    divsd   K6(%rip), %xmm13
    mulsd   %xmm9, %xmm13

    /* P3L = (11 s2 - 7 s3 + 2 s4) / 6 ; times w3 */
    movapd  %xmm2, %xmm14
    mulsd   K11(%rip), %xmm14           # 11 s2
    movapd  %xmm3, %xmm15
    mulsd   K7(%rip), %xmm15            # 7 s3
    subsd   %xmm15, %xmm14
    movapd  %xmm4, %xmm15
    addsd   %xmm4, %xmm15               # 2 s4
    addsd   %xmm15, %xmm14
    divsd   K6(%rip), %xmm14
    mulsd   %xmm10, %xmm14

    addsd   %xmm13, %xmm12
    addsd   %xmm14, %xmm12              # l_hat

    /* l = f*l + (1-f)*s2 */
    mulsd   56(%rsp), %xmm12
    movsd   64(%rsp), %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm12              # l in xmm12

    movsd   88(%rsp), %xmm13            # r in xmm13

    /* if (r - s2) * (s2 - l) <= 0 then r = l = s2 */
    movapd  %xmm13, %xmm14
    subsd   %xmm2, %xmm14               # r - s2
    movapd  %xmm2, %xmm15
    subsd   %xmm12, %xmm15              # s2 - l
    mulsd   %xmm15, %xmm14              # product
    xorpd   %xmm15, %xmm15
    ucomisd %xmm15, %xmm14              # compare product with 0
    ja      .Lkeep                      # product > 0: keep
    jp      .Lkeep                      # unordered (NaN): keep, as the C test would
    movapd  %xmm2, %xmm13
    movapd  %xmm2, %xmm12
.Lkeep:

    movsd   %xmm13, (%rbx,%r11)         # qp = r
    movsd   %xmm12, (%r15,%r11)         # qm = l

    add     $8, %r11
    cmp     $56, %r11
    jne     .Lvar

    /* clamp density (var 0) and pressure (var 4) of qm and qp for this cell */
    movsd   (%r15), %xmm12
    maxsd   72(%rsp), %xmm12
    movsd   %xmm12, (%r15)
    movsd   (%rbx), %xmm12
    maxsd   72(%rsp), %xmm12
    movsd   %xmm12, (%rbx)

    movsd   32(%r15), %xmm12
    maxsd   80(%rsp), %xmm12
    movsd   %xmm12, 32(%r15)
    movsd   32(%rbx), %xmm12
    maxsd   80(%rsp), %xmm12
    movsd   %xmm12, 32(%rbx)

    /* advance to next cell */
    add     $8, %r14
    add     $56, %rbp
    add     $56, %r15
    add     $56, %rbx
    dec     %r12
    jnz     .Lcell

.Ldone:
    add     $96, %rsp
    pop     %r15
    pop     %r14
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   spark_weno, .-spark_weno

    .section .rodata
    .p2align 3
K1:     .double 1.0
K5:     .double 5.0
K6:     .double 6.0
K7:     .double 7.0
K11:    .double 11.0
K025:   .double 0.25
K1312:  .double 1.0833333333333333      # 13/12
EPS:    .double 1e-36
D1:     .double 0.1
D3:     .double 0.3
D6:     .double 0.6

    .section .note.GNU-stack,"",@progbits
