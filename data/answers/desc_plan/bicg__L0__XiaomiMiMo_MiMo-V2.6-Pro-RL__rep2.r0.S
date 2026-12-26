/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * A is an n x m matrix stored row-major: element (i,j) is A[i*m + j].
 * s,p hold m doubles; q,r hold n doubles; no two arrays overlap; m,n >= 1.
 *
 * Semantics (see the C reference):
 *     zero s; for every row i:  s += r[i] * row i ;  q[i] = row i . p
 *
 * System V AMD64 ABI:
 *     m = %rdi  n = %rsi  A = %rdx  s = %rcx  q = %r8  p = %r9  r = 8(%rsp)
 *
 * Vectorisation: 4 doubles/iteration with AVX (256-bit), 128-bit and scalar
 * VEX forms for the m % 4 tail.  Every access is unaligned by design.
 */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:

        /* ---------- prologue ------------------------------------------ */
        /* read the stack argument before the pushes move %rsp          */
        movq    8(%rsp), %rax           /* r                            */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rax, %r15              /* r  (current r[i])            */
        movq    %rdi, %rbx              /* m                            */
        movq    %rsi, %rbp              /* n  = rows remaining          */
        movq    %rdx, %r14              /* A  = start of current row    */
        movq    %rcx, %r12              /* s  base                      */
        movq    %r9 , %r13              /* p  base                      */
        /* %r8 = q pointer (advanced row by row)                        */

        movq    %rbx, %r9
        andq    $3, %r9                 /* rem      = m & 3             */
        movq    %rbx, %r10
        andq    $-4, %r10               /* m4       = m & ~3 (elems)    */
        shlq    $3, %r10                /* vecBytes = 8 * m4            */

        /* ---------- phase 1: s[0..m-1] = 0 ---------------------------- */
        vxorpd  %ymm7, %ymm7, %ymm7     /* one zero vector for all stores */
        movq    %r12, %rdi              /* s cursor                     */
        leaq    (%r12,%r10), %rdx       /* end of the 256-bit part      */
        cmpq    %rdx, %rdi
        jae     .Lzero_vec_done
        .p2align 4
.Lzero_vec:
        vmovupd %ymm7, (%rdi)           /* store 32 bytes of zeros      */
        addq    $32, %rdi
        cmpq    %rdx, %rdi
        jb      .Lzero_vec
.Lzero_vec_done:
        testb   $2, %r9b                /* rem & 2                      */
        jz      .Lzero_tail1
        vmovupd %xmm7, (%rdi)           /* 16 bytes of zeros            */
        addq    $16, %rdi
.Lzero_tail1:
        testb   $1, %r9b                /* rem & 1                      */
        jz      .Lrows_pre
        vmovsd  %xmm7, (%rdi)           /* 8 bytes of zeros             */

        /* ---------- phase 2: loop over the rows of A ------------------ */
        .p2align 4
.Lrows_pre:
        testq   %rbp, %rbp
        jz      .Ldone
        .p2align 4
.Lrows:
        vbroadcastsd (%r15), %ymm1      /* ymm1 = r[i] in all lanes     */
        vxorpd  %ymm0, %ymm0, %ymm0     /* q partial sums (4 lanes)     */
        vxorpd  %xmm9, %xmm9, %xmm9     /* q partial sums (tail lanes)  */
        movq    %r14, %rdx              /* A cursor                     */
        movq    %r12, %rdi              /* s cursor                     */
        movq    %r13, %rsi              /* p cursor                     */
        leaq    (%r14,%r10), %rcx       /* end of the 256-bit part      */
        cmpq    %rcx, %rdx
        jae     .Lvec_done

        /* ----- 4 columns per iteration ------------------------------- */
        .p2align 4
.Lvec:
        vmovupd (%rdx), %ymm2           /* A[i][j .. j+3]               */
        vmovupd (%rsi), %ymm3           /* p[j .. j+3]                  */
        vmulpd  %ymm2, %ymm1, %ymm4     /* r[i] * A chunk               */
        vaddpd  (%rdi), %ymm4, %ymm5    /* s chunk + r[i]*A chunk       */
        vmovupd %ymm5, (%rdi)           /* s chunk back                 */
        vmulpd  %ymm3, %ymm2, %ymm6     /* A chunk * p chunk            */
        vaddpd  %ymm6, %ymm0, %ymm0     /* accumulate q partials        */
        addq    $32, %rdx
        addq    $32, %rdi
        addq    $32, %rsi
        cmpq    %rcx, %rdx
        jb      .Lvec
.Lvec_done:

        /* ----- tail: 2 columns (iff m & 2) ---------------------------- */
        testb   $2, %r9b
        jz      .Ltail1
        vmovupd (%rdx), %xmm2           /* A[i][j .. j+1]               */
        vmovupd (%rsi), %xmm3           /* p[j .. j+1]                  */
        vmulpd  %xmm2, %xmm1, %xmm4     /* r[i] * A (xmm1 = 2-lane)     */
        vaddpd  (%rdi), %xmm4, %xmm5    /* s + r[i]*A                   */
        vmovupd %xmm5, (%rdi)
        vmulpd  %xmm3, %xmm2, %xmm6     /* A * p                        */
        vaddpd  %xmm6, %xmm9, %xmm9
        addq    $16, %rdx
        addq    $16, %rdi
        addq    $16, %rsi

        /* ----- tail: 1 column (iff m & 1) ----------------------------- */
.Ltail1:
        testb   $1, %r9b
        jz      .Lreduce
        vmovsd  (%rdx), %xmm2           /* A[i][j]                      */
        vmulsd  %xmm2, %xmm1, %xmm4     /* r[i] * A[i][j]               */
        vaddsd  (%rdi), %xmm4, %xmm5    /* s[j] + r[i]*A[i][j]          */
        vmovsd  %xmm5, (%rdi)
        vmovsd  (%rsi), %xmm3           /* p[j]                         */
        vmulsd  %xmm3, %xmm2, %xmm6     /* A[i][j] * p[j]               */
        vaddsd  %xmm6, %xmm9, %xmm9     /* lane 1 of xmm9 is preserved  */

        /* ----- horizontal reduction and store of q[i] ------------------ */
.Lreduce:
        vextractf128 $1, %ymm0, %xmm8   /* high half of the 4-lane sum  */
        vaddpd  %xmm8, %xmm0, %xmm0     /* [a+c, b+d]                   */
        vunpckhpd %xmm0, %xmm0, %xmm8   /* xmm8[0] = b+d                */
        vaddsd  %xmm8, %xmm0, %xmm0     /* xmm0[0] = a+b+c+d            */
        vunpckhpd %xmm9, %xmm9, %xmm8   /* tail 2-lane high lane        */
        vaddsd  %xmm8, %xmm9, %xmm9     /* tail scalar sum              */
        vaddsd  %xmm9, %xmm0, %xmm0     /* add the tail part            */
        vmovsd  %xmm0, (%r8)            /* q[i]                         */

        /* ----- row bookkeeping ---------------------------------------- */
        leaq    (%r14,%rbx,8), %r14     /* next row: A += 8*m just once */
        addq    $8, %r15                /* next r[i]                    */
        addq    $8, %r8                 /* next q[i]                    */
        decq    %rbp
        jnz     .Lrows

        /* ---------- epilogue ------------------------------------------- */
.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   bicg, .-bicg
