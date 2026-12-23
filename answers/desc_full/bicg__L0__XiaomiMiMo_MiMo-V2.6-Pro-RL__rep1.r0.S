/*
 *  void bicg(long m, long n, const double *A, double *s,
 *            double *q, const double *p, const double *r);
 *
 *  A is n x m, row major (A[i*m + j]); s,p have m elements; q,r have n.
 *
 *  x86-64 System V:  rdi=m  rsi=n  rdx=A  rcx=s  r8=q  r9=p  16(%rbp)=r
 *
 *  Register map:
 *      %rbx = m                  (constant)
 *      %r12 = rows left          (constant across the row)
 *      %r13 = A pointer          (advances by one row each iteration)
 *      %r14 = s base pointer     (constant)
 *      %r15 = q pointer          (advances one element per row)
 *      %r10 = p base pointer     (constant)
 *      %r8  = r pointer          (advances one element per row)
 *
 *  Inner loop (per row):
 *      ymm1                       = broadcast r[i]
 *      ymm2, ymm3                 = q[i] partial accumulators (4 lanes each)
 *      ymm0                       = q[i] accumulator for a scalar tail
 *      %rdx/%rcx/%rdi             = running s / A / p pointers
 *      %rsi                       = elements left in the row
 */

        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp                /* keep %rsp 16-byte aligned */

        movq    %rdi, %rbx              /* m  */
        movq    %rsi, %r12              /* n  */
        movq    %rdx, %r13              /* A  */
        movq    %rcx, %r14              /* s  */
        movq    %r8, %r15               /* q  */
        movq    %r9, %r10               /* p  */
        movq    16(%rbp), %r8           /* r  */

        /* -------------------------------------------------------
         * s[i] = 0.0  for i in [0, m)
         * ------------------------------------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r14, %rdx
        movq    %rbx, %rcx
        cmpq    $4, %rcx
        jb      .Lz_scalar
.Lz_vec:
        vmovupd %ymm0, (%rdx)
        addq    $32, %rdx
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lz_vec
.Lz_scalar:
        testq   %rcx, %rcx
        jz      .Lrow_loop
.Lz_loop:
        vmovsd  %xmm0, (%rdx)
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lz_loop

        /* -------------------------------------------------------
         * for (i = 0; i < n; i++) { q[i] = 0; for j: ... }
         * ------------------------------------------------------- */
        .p2align 4
.Lrow_loop:
        testq   %r12, %r12
        jz      .Ldone

        vmovsd  (%r8), %xmm1            /* r[i]                    */
        vbroadcastsd %xmm1, %ymm1       /* ymm1 = [r[i] x 4]       */
        vxorpd  %ymm0, %ymm0, %ymm0     /* scalar-tail accumulator */
        vxorpd  %ymm2, %ymm2, %ymm2     /* q partials  0..3        */
        vxorpd  %ymm3, %ymm3, %ymm3     /* q partials  4..7        */

        movq    %r14, %rdx              /* s ptr                   */
        movq    %r13, %rcx              /* A ptr                   */
        movq    %r10, %rdi              /* p ptr                   */
        movq    %rbx, %rsi              /* m elements remaining    */

        /* --- 8 elements per iteration ------------------------- */
        .p2align 4
.Lv8:
        cmpq    $8, %rsi
        jb      .Lv8_done

        vmovupd (%rcx), %ymm4           /* A row chunk 0           */
        vmovupd 32(%rcx), %ymm5         /* A row chunk 1           */

        vmulpd  %ymm1, %ymm4, %ymm6     /* r[i] * A                 */
        vmulpd  %ymm1, %ymm5, %ymm7
        vaddpd  (%rdx), %ymm6, %ymm6    /* s + r[i] * A             */
        vaddpd  32(%rdx), %ymm7, %ymm7
        vmovupd %ymm6, (%rdx)
        vmovupd %ymm7, 32(%rdx)

        vmulpd  (%rdi), %ymm4, %ymm4    /* A * p                    */
        vmulpd  32(%rdi), %ymm5, %ymm5
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm3, %ymm3

        addq    $64, %rdx
        addq    $64, %rcx
        addq    $64, %rdi
        subq    $8, %rsi
        jmp     .Lv8

        /* --- 4 elements --------------------------------------- */
.Lv8_done:
        cmpq    $4, %rsi
        jb      .Lscalar
        vmovupd (%rcx), %ymm4
        vmulpd  %ymm1, %ymm4, %ymm6
        vaddpd  (%rdx), %ymm6, %ymm6
        vmovupd %ymm6, (%rdx)
        vmulpd  (%rdi), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        addq    $32, %rdx
        addq    $32, %rcx
        addq    $32, %rdi
        subq    $4, %rsi

        /* --- 1 element at a time ------------------------------ */
.Lscalar:
        testq   %rsi, %rsi
        jz      .Lreduce
.Ls_loop:
        vmovsd  (%rcx), %xmm4            /* A[i*m + j]             */
        vmulsd  %xmm1, %xmm4, %xmm5     /* r[i] * A               */
        vaddsd  (%rdx), %xmm5, %xmm5    /* s[j] + r[i]*A          */
        vmovsd  %xmm5, (%rdx)
        vmulsd  (%rdi), %xmm4, %xmm4    /* A * p[j]               */
        vaddsd  %xmm4, %xmm0, %xmm0     /* tail accumulator       */
        addq    $8, %rdx
        addq    $8, %rcx
        addq    $8, %rdi
        decq    %rsi
        jnz     .Ls_loop

        /* --- horizontal reduction -> q[i] --------------------- */
.Lreduce:
        vaddpd  %ymm3, %ymm2, %ymm2     /* merge 2 x 4 lanes      */
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2     /* 2 partial sums         */
        vpermilpd $1, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2     /* 4-lane sum in lane 0   */
        vaddsd  %xmm0, %xmm2, %xmm2     /* + scalar tail terms    */
        vmovsd  %xmm2, (%r15)

        addq    $8, %r15                /* q ++                   */
        addq    $8, %r8                 /* r ++                   */
        leaq    (%r13, %rbx, 8), %r13   /* A += m (next row)      */
        decq    %r12
        jmp     .Lrow_loop

.Ldone:
        vzeroupper
        leave
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
