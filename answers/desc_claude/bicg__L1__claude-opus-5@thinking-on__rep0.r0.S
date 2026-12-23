/* bicg: BiCG kernel
 *   void bicg(long m, long n, const double *A, double *s,
 *             double *q, const double *p, const double *r)
 *
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
 *
 *   s[0..m-1] = 0
 *   for i in 0..n-1:
 *       q[i] = sum_j A[i*m+j] * p[j]
 *       for j in 0..m-1: s[j] += r[i] * A[i*m+j]
 */

    .text
    .globl  bicg
    .type   bicg, @function
    .align  16
bicg:
    pushq   %rbx
    pushq   %rbp
    movq    24(%rsp), %r10          /* r  (7th argument, on stack)        */

    testq   %rdi, %rdi
    jle     .Ldone                  /* nothing to do if m <= 0            */

/* ---------------- s[0..m-1] = 0 ---------------- */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    leaq    -3(%rdi), %rbp          /* m - 3                              */
.Lzero4:
    cmpq    %rbp, %rax
    jge     .Lzero1
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lzero4
.Lzero1:
    cmpq    %rdi, %rax
    jge     .Lzerodone
    vmovsd  %xmm0, (%rcx,%rax,8)
    addq    $1, %rax
    jmp     .Lzero1
.Lzerodone:

    testq   %rsi, %rsi
    jle     .Ldone                  /* nothing to do if n <= 0            */

    leaq    0(,%rdi,8), %rbx        /* row stride in bytes = m*8          */
    xorq    %rax, %rax              /* i = 0                              */

/* ---------------- loop over rows ---------------- */
    .align  16
.Lrow:
    vbroadcastsd (%r10,%rax,8), %ymm3   /* ymm3 = r[i] (all lanes)        */
    vxorpd  %ymm1, %ymm1, %ymm1         /* dot accumulator #1             */
    vxorpd  %ymm7, %ymm7, %ymm7         /* dot accumulator #2             */
    xorq    %r11, %r11                  /* j = 0                          */

    movq    %rdi, %rbp
    subq    $8, %rbp                    /* m - 8                          */

    .align  16
.Lcol8:
    cmpq    %rbp, %r11
    jg      .Lcol4pre

    vmovupd (%rdx,%r11,8), %ymm2        /* A[i][j .. j+3]                 */
    vmovupd 32(%rdx,%r11,8), %ymm4      /* A[i][j+4 .. j+7]               */

    vmulpd  (%r9,%r11,8), %ymm2, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  32(%r9,%r11,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm7, %ymm7

    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  (%rcx,%r11,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%r11,8)

    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  32(%rcx,%r11,8), %ymm4, %ymm4
    vmovupd %ymm4, 32(%rcx,%r11,8)

    addq    $8, %r11
    jmp     .Lcol8

.Lcol4pre:
    vaddpd  %ymm7, %ymm1, %ymm1         /* merge the two accumulators     */
    addq    $4, %rbp                    /* m - 4                          */

    .align  16
.Lcol4:
    cmpq    %rbp, %r11
    jg      .Lreduce

    vmovupd (%rdx,%r11,8), %ymm2
    vmulpd  (%r9,%r11,8), %ymm2, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  (%rcx,%r11,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%r11,8)

    addq    $4, %r11
    jmp     .Lcol4

/* horizontal sum of ymm1 -> xmm1[0] */
.Lreduce:
    vextractf128 $1, %ymm1, %xmm0
    vaddpd  %xmm0, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1

/* scalar remainder (at most 3 elements) */
.Lcol1:
    cmpq    %rdi, %r11
    jge     .Lstore
    vmovsd  (%rdx,%r11,8), %xmm2
    vmulsd  (%r9,%r11,8), %xmm2, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  (%rcx,%r11,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%r11,8)
    addq    $1, %r11
    jmp     .Lcol1

.Lstore:
    vmovsd  %xmm1, (%r8,%rax,8)         /* q[i] = dot                     */
    addq    %rbx, %rdx                  /* A += m (next row)              */
    addq    $1, %rax
    cmpq    %rsi, %rax
    jl      .Lrow

.Ldone:
    vzeroupper
    popq    %rbp
    popq    %rbx
    ret
    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
