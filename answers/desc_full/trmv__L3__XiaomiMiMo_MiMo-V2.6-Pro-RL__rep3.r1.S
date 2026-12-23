/*
 * void trmv(long n, const double *L, const double *x, double *y);
 *
 *   y[i] = sum_{j=0..i} L[i*n + j] * x[j]
 *
 * L is n x n, row-major; only j <= i is referenced.
 * x86-64 System V (Linux), GNU assembler (AT&T syntax), AVX/AVX2 only.
 * No function calls.
 */

        .text
        .p2align 4
        .globl  trmv
        .type   trmv, @function
trmv:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              /* n                          */
        leaq    (,%rdi,8), %rbp         /* row stride = 8*n bytes     */
        movq    %rsi, %r14              /* running L row pointer      */
        movq    %rdx, %r12              /* x base pointer             */
        movq    %rcx, %r13              /* running y pointer          */
        xorl    %eax, %eax              /* i = 0                      */
        testq   %r15, %r15
        jle     .Ldone

/* ------------------------------------------------------------------
 * row loop:  y[i] = dot( L[i,0..i], x[0..i] )
 *
 *   %rbx : number of elements of the row that are still unprocessed
 *   %rsi : current read position in the L row
 *   %rdx : current read position in x
 *   %ymm0..%ymm7 : 8 accumulators x 4 doubles  (vector parts)
 *   %xmm11       : 2-wide accumulator          (2-element tail)
 *   %xmm10       : scalar accumulator          (1-element tail)
 * ---------------------------------------------------------------- */
        .p2align 4
.Lrow:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %xmm10, %xmm10, %xmm10
        vxorpd  %xmm11, %xmm11, %xmm11

        leaq    1(%rax), %rbx           /* length of this row = i+1   */
        movq    %r14, %rsi
        movq    %r12, %rdx

        cmpq    $32, %rbx
        jb      .Lt16

/* ---- main vector loop: 32 doubles per iteration ------------------ */
        .p2align 4
.Lbig:
        vmovupd  0(%rsi), %ymm8
        vmovupd  0(%rdx), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm0, %ymm0

        vmovupd  32(%rsi), %ymm8
        vmovupd  32(%rdx), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm1, %ymm1

        vmovupd  64(%rsi), %ymm8
        vmovupd  64(%rdx), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm2, %ymm2

        vmovupd  96(%rsi), %ymm8
        vmovupd  96(%rdx), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm3, %ymm3

        vmovupd  128(%rsi), %ymm8
        vmovupd  128(%rdx), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm4, %ymm4

        vmovupd  160(%rsi), %ymm8
        vmovupd  160(%rdx), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm5, %ymm5

        vmovupd  192(%rsi), %ymm8
        vmovupd  192(%rdx), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm6, %ymm6

        vmovupd  224(%rsi), %ymm8
        vmovupd  224(%rdx), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm7, %ymm7

        leaq    256(%rsi), %rsi         /* +32 doubles                */
        leaq    256(%rdx), %rdx         /* +32 doubles                */
        subq    $32, %rbx
        cmpq    $32, %rbx
        jae     .Lbig

/* ---- tail: 16 doubles = 4 x ymm --------------------------------- */
.Lt16:
        cmpq    $16, %rbx
        jb      .Lt8
        vmovupd  0(%rsi), %ymm8
        vmovupd  0(%rdx), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm0, %ymm0

        vmovupd  32(%rsi), %ymm8
        vmovupd  32(%rdx), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm1, %ymm1

        vmovupd  64(%rsi), %ymm8
        vmovupd  64(%rdx), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm2, %ymm2

        vmovupd  96(%rsi), %ymm8
        vmovupd  96(%rdx), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm3, %ymm3

        leaq    128(%rsi), %rsi         /* +16 doubles                */
        leaq    128(%rdx), %rdx         /* +16 doubles                */
        subq    $16, %rbx

/* ---- tail: 8 doubles = 2 x ymm ---------------------------------- */
.Lt8:
        cmpq    $8, %rbx
        jb      .Lt4
        vmovupd  0(%rsi), %ymm8
        vmovupd  0(%rdx), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm4, %ymm4

        vmovupd  32(%rsi), %ymm8
        vmovupd  32(%rdx), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm5, %ymm5

        leaq    64(%rsi), %rsi          /* +8 doubles                 */
        leaq    64(%rdx), %rdx          /* +8 doubles                 */
        subq    $8, %rbx

/* ---- tail: 4 doubles = 1 x ymm ---------------------------------- */
.Lt4:
        cmpq    $4, %rbx
        jb      .Lt2
        vmovupd  0(%rsi), %ymm8
        vmovupd  0(%rdx), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm6, %ymm6

        leaq    32(%rsi), %rsi          /* +4 doubles                 */
        leaq    32(%rdx), %rdx          /* +4 doubles                 */
        subq    $4, %rbx

/* ---- tail: 2 doubles = 1 x xmm ---------------------------------- */
.Lt2:
        cmpq    $2, %rbx
        jb      .Lt1
        vmovupd  0(%rsi), %xmm8         /* 2 doubles                  */
        vmovupd  0(%rdx), %xmm9
        vmulpd   %xmm9, %xmm8, %xmm8
        vaddpd   %xmm8, %xmm11, %xmm11

        leaq    16(%rsi), %rsi          /* +2 doubles                 */
        leaq    16(%rdx), %rdx          /* +2 doubles                 */
        subq    $2, %rbx

/* ---- tail: 1 double --------------------------------------------- */
.Lt1:
        cmpq    $1, %rbx
        jb      .Lreduce
        vmovsd   0(%rsi), %xmm8
        vmovsd   0(%rdx), %xmm9
        vmulsd   %xmm9, %xmm8, %xmm8
        vaddsd   %xmm8, %xmm10, %xmm10

/* ---- horizontal reduction and store of y[i] ---------------------- */
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0     /* sum of 8 accumulators      */

        vextractf128 $1, %ymm0, %xmm8
        vaddpd  %xmm8, %xmm0, %xmm0     /* [s0+s2, s1+s3]             */
        vhaddpd %xmm0, %xmm0, %xmm0     /* low = s0+s1+s2+s3          */
        vhaddpd %xmm11, %xmm11, %xmm11  /* low = 2-tail sum           */
        vaddsd  %xmm11, %xmm0, %xmm0
        vaddsd  %xmm10, %xmm0, %xmm0    /* plus 1-tail                */
        vmovsd  %xmm0, (%r13)           /* y[i]                       */

/* ---- next row --------------------------------------------------- */
        addq    %rbp, %r14              /* L row += n doubles         */
        addq    $8, %r13                /* y++                        */
        incq    %rax
        cmpq    %r15, %rax
        jb      .Lrow

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
