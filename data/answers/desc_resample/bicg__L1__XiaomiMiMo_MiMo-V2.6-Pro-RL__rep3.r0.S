/*
 * void bicg(long m, long n, const double *A, double *s,
 *           double *q, const double *p, const double *r);
 *
 * SysV AMD64:  rdi=m  rsi=n  rdx=A  rcx=s  r8=q  r9=p  8(%rsp)=r
 *
 * A is n x m, row major:  A[i*m + j]
 *
 *   for all j: s[j] = 0
 *   for i = 0 .. n-1:
 *       q[i] = sum_j A[i*m+j] * p[j]
 *       for all j: s[j] += r[i] * A[i*m+j]
 *
 * Uses AVX (256 bit) - no AVX-512, no other function is called.
 */

        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        movq    8(%rsp), %r10           /* r  (first stack argument)  */
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r15

        movq    %rdi, %rbx              /* m                          */
        movq    %rsi, %r11              /* n  (row counter)           */
        movq    %rdx, %r12              /* A  (row pointer)           */
        movq    %rcx, %r13              /* s  (base)                  */
        movq    %r9,  %r15              /* p  (base)                  */

        /* ---------------------------------------------------------- */
        /* s[j] = 0  for j = 0 .. m-1                                  */
        /* ---------------------------------------------------------- */
        vpxor   %ymm0, %ymm0, %ymm0
        movq    %r13, %rdx
        movq    %rbx, %rax
        cmpq    $8, %rax
        jb      .Ls4
.Ls8:
        vmovupd %ymm0, (%rdx)
        vmovupd %ymm0, 32(%rdx)
        addq    $64, %rdx
        subq    $8, %rax
        cmpq    $8, %rax
        jae     .Ls8
.Ls4:
        cmpq    $4, %rax
        jb      .Ls1
        vmovupd %ymm0, (%rdx)
        addq    $32, %rdx
        subq    $4, %rax
.Ls1:
        testq   %rax, %rax
        jz      .Lrows
.Ls1_loop:
        vmovsd  %xmm0, (%rdx)           /* store 8 zero bytes         */
        addq    $8, %rdx
        decq    %rax
        jnz     .Ls1_loop

        /* ---------------------------------------------------------- */
        /* row loop                                                    */
        /* ---------------------------------------------------------- */
        .p2align 4
.Lrows:
        vbroadcastsd (%r10), %ymm7      /* ymm7 = [r[i]] x 4          */
        vpxor   %ymm0, %ymm0, %ymm0     /* q accumulators (2 chains)  */
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %xmm8, %xmm8, %xmm8     /* scalar tail accumulator    */

        movq    %rbx, %rcx              /* j counter = m              */
        movq    %r12, %rdx              /* A row pointer              */
        movq    %r15, %rsi              /* p pointer                  */
        movq    %r13, %rdi              /* s pointer                  */

        cmpq    $8, %rcx
        jb      .Lj4

        .p2align 4
.Lj8:
        vmovupd (%rdx),   %ymm2         /* a0 = A[i][j..j+3]          */
        vmovupd 32(%rdx), %ymm3         /* a1 = A[i][j+4..j+7]        */
        vmovupd (%rsi),   %ymm4         /* p0                         */
        vmovupd 32(%rsi), %ymm5         /* p1                         */

        vmulpd  %ymm4, %ymm2, %ymm6     /* t0 = a0*p0                 */
        vmulpd  %ymm5, %ymm3, %ymm5     /* t1 = a1*p1                 */
        vaddpd  %ymm6, %ymm0, %ymm0     /* q even chain               */
        vaddpd  %ymm5, %ymm1, %ymm1     /* q odd  chain               */

        vmulpd  %ymm7, %ymm2, %ymm2     /* r[i]*a0                    */
        vmulpd  %ymm7, %ymm3, %ymm3     /* r[i]*a1                    */
        vaddpd  (%rdi),   %ymm2, %ymm2
        vaddpd  32(%rdi), %ymm3, %ymm3
        vmovupd %ymm2, (%rdi)
        vmovupd %ymm3, 32(%rdi)

        addq    $64, %rdx
        addq    $64, %rsi
        addq    $64, %rdi
        subq    $8, %rcx
        cmpq    $8, %rcx
        jae     .Lj8

.Lj4:
        cmpq    $4, %rcx
        jb      .Lj1
        vmovupd (%rdx), %ymm2
        vmovupd (%rsi), %ymm4
        vmulpd  %ymm4, %ymm2, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        vmulpd  %ymm7, %ymm2, %ymm2
        vaddpd  (%rdi), %ymm2, %ymm2
        vmovupd %ymm2, (%rdi)
        addq    $32, %rdx
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $4, %rcx

.Lj1:
        testq   %rcx, %rcx
        jz      .Lreduce
.Lj1_loop:
        vmovsd  (%rdx), %xmm2
        vmulsd  (%rsi), %xmm2, %xmm2    /* a * p[j]                   */
        vaddsd  %xmm2, %xmm8, %xmm8
        vmovsd  (%rdx), %xmm2
        vmulsd  %xmm7, %xmm2, %xmm2     /* r[i] * a                   */
        vaddsd  (%rdi), %xmm2, %xmm2
        vmovsd  %xmm2, (%rdi)
        addq    $8, %rdx
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %rcx
        jnz     .Lj1_loop

.Lreduce:
        vextractf128 $1, %ymm0, %xmm2
        vextractf128 $1, %ymm1, %xmm3
        vaddpd  %xmm2, %xmm0, %xmm0
        vaddpd  %xmm3, %xmm1, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm8, %xmm0, %xmm0     /* add the scalar tail sum    */
        vhaddpd %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8)            /* q[i] = ...                 */

        addq    $8, %r8                 /* next q element             */
        addq    $8, %r10                /* next r element             */
        leaq    (%r12, %rbx, 8), %r12   /* next row of A              */
        decq    %r11
        jnz     .Lrows

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
