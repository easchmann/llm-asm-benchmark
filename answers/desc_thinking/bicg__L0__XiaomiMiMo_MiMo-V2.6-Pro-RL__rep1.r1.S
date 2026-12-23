/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 *   A : n x m matrix, row-major,  A(i, j) = A[i*m + j]
 *   s, p : m elements      (s is an output)
 *   q, r : n elements      (q is an output)
 *
 * System V AMD64 entry:
 *   rdi = m   rsi = n   rdx = A   rcx = s
 *   r8  = q   r9  = p   8(%rsp) = r
 *
 * Uses AVX only (no AVX-512).  Calls nothing.
 *
 * NOTE on XMM/YMM element counts (the bugs in the previous attempt):
 *      xmm register = 4 doubles??  NO!  xmm = 16 bytes = 2 doubles
 *      ymm register = 32 bytes = 4 doubles
 * All movement below is sized explicitly (32 B per ymm, 8 B per double).
 */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        /* read the 7th argument before any push (it is at 8(%rsp)) */
        movq    8(%rsp), %r11              /* r */

        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx                 /* m  (column count)     */
        movq    %rsi, %rbp                 /* n  (row counter)      */
        movq    %rdx, %r12                 /* A  (row pointer)      */
        movq    %rcx, %r13                 /* s  (base)             */
        movq    %r8,  %r14                 /* q  (row pointer)      */
        movq    %r9,  %r15                 /* p  (base)             */
        /* r11 = r  (row pointer)                                    */

        /* ------------------------------------------------------- */
        /*  for (i = 0; i < m; i++) s[i] = 0.0;                    */
        /*   one vmovupd clears 4 doubles (32 B)                    */
        /* ------------------------------------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r13, %rdi
        movq    %rbx, %rax                 /* remaining              */
.Lz4:
        cmpq    $4, %rax
        jb      .Lzscal
        vmovupd %ymm0, (%rdi)              /* zero 4 doubles = 32 B  */
        addq    $32, %rdi
        subq    $4, %rax                   /* 4 elements done        */
        jmp     .Lz4
.Lzscal:
        testq   %rax, %rax
        jz      .Lzdone
.Lz1:
        vmovsd  %xmm0, (%rdi)              /* zero one double = 8 B  */
        addq    $8, %rdi
        decq    %rax
        jnz     .Lz1
.Lzdone:

        testq   %rbp, %rbp
        jz      .Lexit

        movq    %rbx, %r10
        shlq    $3, %r10                   /* row stride (8*m bytes) */

        /* ------------------------------------------------------- */
        /*  for (i = 0; i < n; i++) { ... }                         */
        /* ------------------------------------------------------- */
.Lrow:
        vbroadcastsd (%r11), %ymm0         /* ymm0 = r[i] broadcast  */

        vxorpd  %ymm1, %ymm1, %ymm1        /* q accum, 4 lanes       */
        vxorpd  %ymm2, %ymm2, %ymm2        /* q accum, 4 lanes       */
        vxorpd  %xmm9, %xmm9, %xmm9        /* q accum for tail       */

        movq    %r12, %rdx                 /* A + i*m               */
        movq    %r13, %rdi                 /* s                     */
        movq    %r15, %rsi                 /* p                     */
        movq    %rbx, %rcx                 /* j remaining = m       */
        movq    %rcx, %r8
        shrq    $3, %r8                    /* steps of 8 doubles    */
        testq   %r8, %r8
        jz      .Ltail

        .p2align 4
.Lv8:
        /* --- first 4 doubles (32 bytes) --- */
        vmovupd (%rdx), %ymm5              /* A  chunk              */
        vmovupd (%rdi), %ymm6              /* s  chunk              */
        vmulpd  %ymm5, %ymm0, %ymm7        /* r[i] * A              */
        vaddpd  %ymm7, %ymm6, %ymm6        /* s + r[i]*A            */
        vmovupd %ymm6, (%rdi)              /* store s               */
        vmovupd (%rsi), %ymm6              /* p  chunk              */
        vmulpd  %ymm5, %ymm6, %ymm7        /* A * p                 */
        vaddpd  %ymm7, %ymm1, %ymm1        /* accumulate q          */

        /* --- next 4 doubles (32 bytes) --- */
        vmovupd 32(%rdx), %ymm5
        vmovupd 32(%rdi), %ymm6
        vmulpd  %ymm5, %ymm0, %ymm7
        vaddpd  %ymm7, %ymm6, %ymm6
        vmovupd %ymm6, 32(%rdi)            /* 32-byte store         */
        vmovupd 32(%rsi), %ymm6
        vmulpd  %ymm5, %ymm6, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2

        addq    $64, %rdx                  /* 8 doubles             */
        addq    $64, %rdi
        addq    $64, %rsi
        subq    $8, %rcx
        decq    %r8
        jnz     .Lv8

        /* ------------------------------------------------------- */
        /*  tail: 0 .. 7 leftover doubles, scalar (correct & simple)*/
        /* ------------------------------------------------------- */
.Ltail:
        testq   %rcx, %rcx
        jz      .Lsum
.Lsc:
        vmovsd  (%rdx), %xmm5              /* A element (8 B)       */
        vmovsd  (%rdi), %xmm6              /* s element (8 B)       */
        vmulsd  %xmm5, %xmm0, %xmm7        /* r[i] * A[j]           */
        vaddsd  %xmm7, %xmm6, %xmm6
        vmovsd  %xmm6, (%rdi)              /* s[j] = ...            */
        vmovsd  (%rsi), %xmm6              /* p element             */
        vmulsd  %xmm5, %xmm6, %xmm7        /* A[j] * p[j]           */
        vaddsd  %xmm7, %xmm9, %xmm9        /* accumulate q          */

        addq    $8, %rdx
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %rcx
        jnz     .Lsc

        /* ------------------------------------------------------- */
        /*  fold the accumulators and store q[i]                    */
        /* ------------------------------------------------------- */
.Lsum:
        /* fold ymm1 = [a b c d]  ->  xmm10[0] = a+b+c+d            */
        vextractf128 $1, %ymm1, %xmm10     /* [c d]                 */
        vaddpd   %xmm10, %xmm1, %xmm10     /* [a+c, b+d]            */
        vpermilpd $1, %xmm10, %xmm11       /* [b+d, a+c]            */
        vaddsd   %xmm11, %xmm10, %xmm10    /* a+b+c+d               */

        /* fold ymm2 and add into xmm10 */
        vextractf128 $1, %ymm2, %xmm11     /* [c d]                 */
        vaddpd   %xmm11, %xmm2, %xmm11     /* [a+c, b+d]            */
        vpermilpd $1, %xmm11, %xmm12       /* [b+d, a+c]            */
        vaddsd   %xmm12, %xmm11, %xmm11    /* sum of ymm2           */
        vaddsd   %xmm11, %xmm10, %xmm10    /* total so far          */

        /* add scalar tail accumulator */
        vaddsd   %xmm9, %xmm10, %xmm10

        vmovsd   %xmm10, (%r14)            /* q[i] = ...            */

        addq    %r10, %r12                 /* next row of A         */
        addq    $8, %r11                   /* r++                   */
        addq    $8, %r14                   /* q++                   */
        decq    %rbp
        jnz     .Lrow

.Lexit:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
