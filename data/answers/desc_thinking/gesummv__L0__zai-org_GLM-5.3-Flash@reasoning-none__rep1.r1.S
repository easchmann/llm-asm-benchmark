/* -------------------------------------------------------------------- */
/*  void gesummv(long n, double alpha, double beta,                      */
/*               const double *A, const double *B,                       */
/*               double *tmp, const double *x, double *y);               */
/*                                                                       */
/*  System V AMD64 / Linux, GNU assembler, AT&T syntax.                  */
/*                                                                       */
/*  Argument locations (mixed INTEGER / SSE args):                       */
/*      n     -> %rdi        alpha -> %xmm0      beta -> %xmm1           */
/*      A     -> %rsi        B     -> %rdx       tmp  -> %rcx            */
/*      x     -> %r8         y     -> %r9                                 */
/*                                                                       */
/*  For each row i the two dot products                                  */
/*      dotA = sum_j A[i][j] * x[j]                                      */
/*      dotB = sum_j B[i][j] * x[j]                                      */
/*  are accumulated with 4-wide AVX vectors (plus a scalar tail) and     */
/*  the results are written as                                           */
/*      tmp[i] = dotA          (scratch, contents not checked)           */
/*      y[i]   = alpha*dotA + beta*dotB                                  */
/*                                                                       */
/*  Only plain AVX (VEX) instructions are used: no AVX2, no AVX-512,     */
/*  no FMA.  A, B and x are only read; only tmp and y are written.       */
/*  No calls are made.  Works for any n >= 1.                            */
/* -------------------------------------------------------------------- */

        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %rbx              /* rbx = n                        */
        mov     %rsi, %r13              /* r13 = current A row pointer    */
        mov     %rdx, %r14              /* r14 = current B row pointer    */
        mov     %rcx, %rbp              /* rbp = current tmp pointer      */
        mov     %r8,  %r12              /* r12 = x                        */
        mov     %r9,  %r15              /* r15 = current y element        */
        lea     (%r9,%rbx,8), %r10      /* r10 = y + n (loop terminator)  */

.Louter:
        cmp     %r10, %r15              /* all rows processed?            */
        je      .Ldone

        /* clear the dot-product accumulators for this row */
        vxorpd  %ymm2, %ymm2, %ymm2     /* A partial sums, vector block 1 */
        vxorpd  %ymm3, %ymm3, %ymm3     /* A partial sums, vector block 2 */
        vxorpd  %ymm4, %ymm4, %ymm4     /* B partial sums, vector block 1 */
        vxorpd  %ymm5, %ymm5, %ymm5     /* B partial sums, vector block 2 */
        vxorpd  %ymm8, %ymm8, %ymm8     /* A partial sums, scalar tail    */
        vxorpd  %ymm9, %ymm9, %ymm9     /* B partial sums, scalar tail    */

        mov     %r12, %rdi              /* rdi = running x pointer        */
        mov     %rbx, %rcx              /* rcx = elements left in row     */

        .p2align 4
.Lloop8:                                /* ---------- 8 elements -------- */
        cmp     $8, %rcx
        jl      .Ltail4
        vmovupd (%rdi), %ymm6           /* x[j..j+3]                      */
        vmovupd (%r13), %ymm7           /* A[i][j..j+3]                   */
        vmulpd  %ymm6, %ymm7, %ymm7     /* A * x                          */
        vaddpd  %ymm7, %ymm2, %ymm2
        vmovupd (%r14), %ymm7           /* B[i][j..j+3]                   */
        vmulpd  %ymm6, %ymm7, %ymm7     /* B * x                          */
        vaddpd  %ymm7, %ymm4, %ymm4
        vmovupd 32(%rdi), %ymm6         /* x[j+4..j+7]                    */
        vmovupd 32(%r13), %ymm7
        vmulpd  %ymm6, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3
        vmovupd 32(%r14), %ymm7
        vmulpd  %ymm6, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm5, %ymm5
        add     $64, %rdi
        add     $64, %r13
        add     $64, %r14
        sub     $8, %rcx
        jnz     .Lloop8

.Ltail4:                                /* ---------- 4 elements -------- */
        cmp     $4, %rcx
        jl      .Ltail1
        vmovupd (%rdi), %ymm6
        vmovupd (%r13), %ymm7
        vmulpd  %ymm6, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2
        vmovupd (%r14), %ymm7
        vmulpd  %ymm6, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm4, %ymm4
        add     $32, %rdi
        add     $32, %r13
        add     $32, %r14
        sub     $4, %rcx
        jnz     .Ltail4

.Ltail1:                                /* ---- scalar tail (0..3) ------ */
        test    %rcx, %rcx
        jz      .Lreduce
        vmovsd  (%rdi), %xmm6           /* x[j]                           */
        vmulsd  (%r13), %xmm6, %xmm7    /* A[i][j] * x[j]                 */
        vmulsd  (%r14), %xmm6, %xmm6    /* B[i][j] * x[j]                 */
        vaddsd  %xmm7, %xmm8, %xmm8
        vaddsd  %xmm6, %xmm9, %xmm9
        add     $8, %rdi
        add     $8, %r13
        add     $8, %r14
        sub     $1, %rcx
        jnz     .Ltail1

.Lreduce:                               /* horizontal reduction           */
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm8, %ymm2, %ymm2     /* fold in scalar-tail terms      */
        vhaddpd %ymm2, %ymm2, %ymm2
        vhaddpd %xmm2, %xmm2, %xmm2     /* xmm2[63:0] = dotA              */
        vmovsd  %xmm2, (%rbp)           /* tmp[i] = dotA                  */

        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm9, %ymm4, %ymm4
        vhaddpd %ymm4, %ymm4, %ymm4
        vhaddpd %xmm4, %xmm4, %xmm4     /* xmm4[63:0] = dotB              */

        /* y[i] = alpha * dotA + beta * dotB */
        vmulsd  %xmm2, %xmm0, %xmm2     /* alpha * dotA                   */
        vmulsd  %xmm4, %xmm1, %xmm4     /* beta  * dotB                   */
        vaddsd  %xmm4, %xmm2, %xmm2
        vmovsd  %xmm2, (%r15)           /* store y[i]                     */

        add     $8, %rbp
        add     $8, %r15                /* advance y pointer              */
        jmp     .Louter

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
