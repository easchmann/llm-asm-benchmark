/*
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * Fifth-order WENO-Z reconstruction of the 7 primitive variables at the
 * left (qm) and right (qp) faces of each of the n cells.
 *
 * Register use on entry:
 *   rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
 *   rcx = qm, r8 = qp
 *
 * Loop state:
 *   r9  = cell index i
 *   r10 = variable index v (0..6)
 *   rax = 7*i + v (element index); cell i-2+k is at byte offset 56*k
 *         from (%rsi,%rax,8)
 *
 * xmm14 = smalldens, xmm15 = smallpres (kept across the loops)
 */

    .text
    .globl spark_weno
    .type  spark_weno, @function

spark_weno:
    movapd %xmm0, %xmm14              # smalldens
    movapd %xmm1, %xmm15              # smallpres

    xorl   %r9d, %r9d                 # i = 0
.Lcell:
    cmpq   %rdi, %r9
    jge    .Ldone

    xorl   %r10d, %r10d               # v = 0
.Lvar:
    leaq   (%r9,%r9,2), %rax          # 3i
    leaq   (%r9,%rax,2), %rax         # 7i
    addq   %r10, %rax                 # 7i + v

    # stencil values s0..s4 -> xmm2..xmm6
    movsd    0(%rsi,%rax,8), %xmm2
    movsd   56(%rsi,%rax,8), %xmm3
    movsd  112(%rsi,%rax,8), %xmm4
    movsd  168(%rsi,%rax,8), %xmm5
    movsd  224(%rsi,%rax,8), %xmm6

    # ---- b1 -> xmm8 ----
    # A = s0 - 2 s1 + s2 -> xmm8
    movapd %xmm3, %xmm7
    addsd  %xmm7, %xmm7               # 2 s1
    movapd %xmm2, %xmm8
    subsd  %xmm7, %xmm8               # s0 - 2 s1
    addsd  %xmm4, %xmm8               # A
    # B = s0 - 4 s1 + 3 s2 -> xmm9
    movapd %xmm3, %xmm7
    addsd  %xmm7, %xmm7
    addsd  %xmm7, %xmm7               # 4 s1
    movapd %xmm2, %xmm9
    subsd  %xmm7, %xmm9               # s0 - 4 s1
    movapd %xmm4, %xmm7
    addsd  %xmm4, %xmm7               # 2 s2
    addsd  %xmm4, %xmm7               # 3 s2
    addsd  %xmm7, %xmm9               # B
    mulsd  %xmm8, %xmm8
    mulsd  c1312(%rip), %xmm8
    mulsd  %xmm9, %xmm9
    mulsd  c025(%rip), %xmm9
    addsd  %xmm9, %xmm8               # b1

    # ---- b2 -> xmm9 ----
    # C = s1 - 2 s2 + s3 -> xmm9
    movapd %xmm4, %xmm7
    addsd  %xmm7, %xmm7               # 2 s2
    movapd %xmm3, %xmm9
    subsd  %xmm7, %xmm9
    addsd  %xmm5, %xmm9               # C
    # D = s1 - s3 -> xmm10
    movapd %xmm3, %xmm10
    subsd  %xmm5, %xmm10              # D
    mulsd  %xmm9, %xmm9
    mulsd  c1312(%rip), %xmm9
    mulsd  %xmm10, %xmm10
    mulsd  c025(%rip), %xmm10
    addsd  %xmm10, %xmm9              # b2

    # ---- b3 -> xmm10 ----
    # E = s2 - 2 s3 + s4 -> xmm10
    movapd %xmm5, %xmm7
    addsd  %xmm7, %xmm7               # 2 s3
    movapd %xmm4, %xmm10
    subsd  %xmm7, %xmm10
    addsd  %xmm6, %xmm10              # E
    # F = 3 s2 - 4 s3 + s4 -> xmm11
    movapd %xmm5, %xmm7
    addsd  %xmm7, %xmm7
    addsd  %xmm7, %xmm7               # 4 s3
    movapd %xmm4, %xmm11
    addsd  %xmm4, %xmm11
    addsd  %xmm4, %xmm11              # 3 s2
    subsd  %xmm7, %xmm11
    addsd  %xmm6, %xmm11              # F
    mulsd  %xmm10, %xmm10
    mulsd  c1312(%rip), %xmm10
    mulsd  %xmm11, %xmm11
    mulsd  c025(%rip), %xmm11
    addsd  %xmm11, %xmm10             # b3

    # ---- tau = |b1 - b3| -> xmm11 ----
    movapd %xmm8, %xmm11
    subsd  %xmm10, %xmm11             # b1 - b3
    movapd %xmm10, %xmm12
    subsd  %xmm8, %xmm12              # b3 - b1
    maxsd  %xmm12, %xmm11             # tau

    # ---- c_k = 1 + tau / (b_k + 1e-36): c1 xmm12, c2 xmm13, c3 xmm7 ----
    addsd  eps(%rip), %xmm8
    movapd %xmm11, %xmm12
    divsd  %xmm8, %xmm12
    addsd  one(%rip), %xmm12

    addsd  eps(%rip), %xmm9
    movapd %xmm11, %xmm13
    divsd  %xmm9, %xmm13
    addsd  one(%rip), %xmm13

    addsd  eps(%rip), %xmm10
    movapd %xmm11, %xmm7
    divsd  %xmm10, %xmm7
    addsd  one(%rip), %xmm7

    # ---- unnormalised weights ----
    # right: ar0 = 0.1 c1 (xmm8), ar1 = 0.6 c2 (xmm9), ar2 = 0.3 c3 (xmm10)
    # left : al0 = 0.3 c1 (xmm11), al1 = 0.6 c2 (xmm12), al2 = 0.1 c3 (xmm13)
    movapd %xmm12, %xmm8
    mulsd  w01(%rip), %xmm8
    movapd %xmm13, %xmm9
    mulsd  w06(%rip), %xmm9
    movapd %xmm7, %xmm10
    mulsd  w03(%rip), %xmm10
    movapd %xmm12, %xmm11
    mulsd  w03(%rip), %xmm11
    movapd %xmm13, %xmm12
    mulsd  w06(%rip), %xmm12
    movapd %xmm7, %xmm13
    mulsd  w01(%rip), %xmm13

    # ---- right face numerator -> xmm0 ----
    # N0R = 2 s0 - 7 s1 + 11 s2
    movapd %xmm2, %xmm7
    mulsd  two(%rip), %xmm7
    movapd %xmm3, %xmm0
    mulsd  seven(%rip), %xmm0
    subsd  %xmm0, %xmm7
    movapd %xmm4, %xmm0
    mulsd  eleven(%rip), %xmm0
    addsd  %xmm0, %xmm7
    mulsd  %xmm8, %xmm7               # ar0 * N0R
    movapd %xmm7, %xmm0               # accumulator

    # N1R = -s1 + 5 s2 + 2 s3
    movapd %xmm4, %xmm7
    mulsd  five(%rip), %xmm7
    movapd %xmm5, %xmm1
    addsd  %xmm1, %xmm1               # 2 s3
    addsd  %xmm1, %xmm7
    movapd %xmm3, %xmm1
    subsd  %xmm1, %xmm7               # - s1
    mulsd  %xmm9, %xmm7               # ar1 * N1R
    addsd  %xmm7, %xmm0

    # N2R = 2 s2 + 5 s3 - s4
    movapd %xmm4, %xmm7
    addsd  %xmm7, %xmm7               # 2 s2
    movapd %xmm5, %xmm1
    mulsd  five(%rip), %xmm1          # 5 s3
    addsd  %xmm1, %xmm7
    movapd %xmm6, %xmm1
    subsd  %xmm1, %xmm7               # - s4
    mulsd  %xmm10, %xmm7              # ar2 * N2R
    addsd  %xmm7, %xmm0

    # divide by 6 * (ar0 + ar1 + ar2)
    movapd %xmm8, %xmm7
    addsd  %xmm9, %xmm7
    addsd  %xmm10, %xmm7
    mulsd  six(%rip), %xmm7
    divsd  %xmm7, %xmm0               # right face (raw) in xmm0

    # ---- left face numerator -> xmm1 ----
    # N0L = -s0 + 5 s1 + 2 s2
    movapd %xmm3, %xmm7
    mulsd  five(%rip), %xmm7
    movapd %xmm4, %xmm1
    addsd  %xmm1, %xmm1               # 2 s2
    addsd  %xmm1, %xmm7
    movapd %xmm2, %xmm1
    subsd  %xmm1, %xmm7               # - s0
    mulsd  %xmm11, %xmm7              # al0 * N0L
    movapd %xmm7, %xmm1               # accumulator

    # N1L = 2 s1 + 5 s2 - s3
    movapd %xmm3, %xmm7
    addsd  %xmm7, %xmm7               # 2 s1
    movapd %xmm4, %xmm2
    mulsd  five(%rip), %xmm2          # 5 s2 (s0 no longer needed)
    addsd  %xmm2, %xmm7
    movapd %xmm5, %xmm2
    subsd  %xmm2, %xmm7               # - s3
    mulsd  %xmm12, %xmm7              # al1 * N1L
    addsd  %xmm7, %xmm1

    # N2L = 11 s2 - 7 s3 + 2 s4
    movapd %xmm4, %xmm7
    mulsd  eleven(%rip), %xmm7
    movapd %xmm5, %xmm2
    mulsd  seven(%rip), %xmm2         # 7 s3
    subsd  %xmm2, %xmm7
    movapd %xmm6, %xmm2
    addsd  %xmm2, %xmm2               # 2 s4
    addsd  %xmm2, %xmm7
    mulsd  %xmm13, %xmm7              # al2 * N2L
    addsd  %xmm7, %xmm1

    # divide by 6 * (al0 + al1 + al2)
    movapd %xmm11, %xmm7
    addsd  %xmm12, %xmm7
    addsd  %xmm13, %xmm7
    mulsd  six(%rip), %xmm7
    divsd  %xmm7, %xmm1               # left face (raw) in xmm1

    # ---- mix with cell value: face = f*face + (1-f)*s2 ----
    movsd  (%rdx,%r9,8), %xmm2        # f = flat[i]
    movsd  one(%rip), %xmm3
    subsd  %xmm2, %xmm3               # 1 - f
    mulsd  %xmm2, %xmm0
    movapd %xmm3, %xmm7
    mulsd  %xmm4, %xmm7
    addsd  %xmm7, %xmm0               # right face
    mulsd  %xmm2, %xmm1
    movapd %xmm3, %xmm7
    mulsd  %xmm4, %xmm7
    addsd  %xmm7, %xmm1               # left face

    # ---- monotonicity check: (right - s2)*(s2 - left) <= 0 -> both = s2 ----
    movapd %xmm0, %xmm7
    subsd  %xmm4, %xmm7               # right - s2
    movapd %xmm4, %xmm2
    subsd  %xmm1, %xmm2               # s2 - left
    mulsd  %xmm2, %xmm7
    xorpd  %xmm2, %xmm2
    comisd %xmm2, %xmm7
    ja     .Lkeep
    movapd %xmm4, %xmm0
    movapd %xmm4, %xmm1
.Lkeep:

    # ---- store ----
    movsd  %xmm1, (%rcx,%rax,8)       # qm (left face)
    movsd  %xmm0, (%r8,%rax,8)        # qp (right face)

    incq   %r10
    cmpq   $7, %r10
    jb     .Lvar

    # ---- density and pressure floors for both faces of cell i ----
    leaq   (%r9,%r9,2), %rax
    leaq   (%r9,%rax,2), %rax         # 7i

    movsd    (%rcx,%rax,8), %xmm0     # qm density
    maxsd    %xmm14, %xmm0
    movsd    %xmm0, (%rcx,%rax,8)
    movsd  32(%rcx,%rax,8), %xmm0     # qm pressure (variable 4)
    maxsd    %xmm15, %xmm0
    movsd    %xmm0, 32(%rcx,%rax,8)

    movsd    (%r8,%rax,8), %xmm0      # qp density
    maxsd    %xmm14, %xmm0
    movsd    %xmm0, (%r8,%rax,8)
    movsd  32(%r8,%rax,8), %xmm0      # qp pressure
    maxsd    %xmm15, %xmm0
    movsd    %xmm0, 32(%r8,%rax,8)

    incq   %r9
    jmp    .Lcell

.Ldone:
    ret

    .size spark_weno, .-spark_weno

    .section .rodata
    .align 8
c1312: .double 1.0833333333333333     # 13/12
c025:  .double 0.25
eps:   .double 1e-36
one:   .double 1.0
two:   .double 2.0
five:  .double 5.0
six:   .double 6.0
seven: .double 7.0
eleven:.double 11.0
w01:   .double 0.1
w03:   .double 0.3
w06:   .double 0.6

    .section .note.GNU-stack,"",@progbits
