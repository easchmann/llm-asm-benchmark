# ---------------------------------------------------------------------------
# syrk.S -- DSYRK-like kernel (GNU assembler, AT&T syntax, x86-64 Linux)
#
#   void syrk(long n, long m, double alpha, double beta,
#             double *C, const double *A);
#
# C (n x n) and A (n x m) are row-major.  For every 0 <= j <= i < n:
#
#     C[i][j] = alpha * (sum_k A[i][k] * A[j][k]) + beta * C[i][j]
#
# C entries with j > i are left completely untouched.
#
# System V AMD64 arguments:
#     rdi = n      rsi = m      xmm0 = alpha      xmm1 = beta
#     rdx = C      rcx = A
#
# Uses only AVX (+ basic integer) instructions; no AVX-512, no FMA,
# and no function calls.
# ---------------------------------------------------------------------------

        .text
        .p2align 4
        .globl  syrk
        .type   syrk, @function

syrk:
        endbr64

        /* save callee-saved registers */
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        /* set up register allocation */
        mov     %rdi, %r15              /* r15  = n                        */
        mov     %rsi, %rbx              /* rbx  = m                        */
        mov     %rdx, %r12              /* r12  = C                        */
        mov     %rcx, %r13              /* r13  = A                        */
        vmovaps %xmm0, %xmm10           /* xmm10 = alpha (scalar)          */
        vmovaps %xmm1, %xmm11           /* xmm11 = beta  (scalar)          */

        xor     %r14, %r14              /* i = 0                           */
        mov     %r13, %r10              /* r10 = &A[i][0]  (row i of A)    */
        mov     %r12, %r11              /* r11 = &C[i][0]  (row i of C)    */

.Louter:                                /* ---------- loop over rows i --- */
        cmp     %r15, %r14
        jae     .Ldone                  /* i >= n : finished               */

        mov     %r13, %r9               /* r9 = &A[j][0], start with j = 0 */
        xor     %rcx, %rcx              /* j = 0                           */

.Linner:                                /* ---------- loop over j: 0..i -- */

        /* dot = sum_k A[i][k] * A[j][k] */
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5

        mov     %r10, %r8               /* r8  = running pointer, row i    */
        mov     %r9,  %rsi              /* rsi = running pointer, row j    */

        mov     %rbx, %rdi
        and     $15,  %rdi              /* elements outside of 16-blocks   */
        mov     %rbx, %rax
        shr     $4,   %rax              /* number of 16-double blocks      */
        test    %rax, %rax
        je      .Lk4

.Lk16:                                  /* 16 doubles per iteration        */
        vmovupd   (%r8),  %ymm0
        vmovupd   (%rsi), %ymm1
        vmulpd    %ymm1, %ymm0, %ymm0
        vaddpd    %ymm0, %ymm2, %ymm2

        vmovupd   32(%r8),  %ymm0
        vmovupd   32(%rsi), %ymm1
        vmulpd    %ymm1, %ymm0, %ymm0
        vaddpd    %ymm0, %ymm3, %ymm3

        vmovupd   64(%r8),  %ymm0
        vmovupd   64(%rsi), %ymm1
        vmulpd    %ymm1, %ymm0, %ymm0
        vaddpd    %ymm0, %ymm4, %ymm4

        vmovupd   96(%r8),  %ymm0
        vmovupd   96(%rsi), %ymm1
        vmulpd    %ymm1, %ymm0, %ymm0
        vaddpd    %ymm0, %ymm5, %ymm5

        add     $128, %r8
        add     $128, %rsi
        dec     %rax
        jne     .Lk16

.Lk4:
        mov     %rdi, %rax
        shr     $2,   %rax              /* 4-double blocks of the tail     */
        test    %rax, %rax
        je      .Lkscalar
.Lk4loop:
        vmovupd (%r8),  %ymm0
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm2, %ymm2
        add     $32, %r8
        add     $32, %rsi
        dec     %rax
        jne     .Lk4loop

.Lkscalar:
        and     $3, %rdi                /* remaining 0 .. 3 elements       */
        vxorpd  %xmm1, %xmm1, %xmm1     /* scalar accumulator (= 0)        */
        test    %rdi, %rdi
        je      .Lkreduce
.Lkscloop:
        vmovsd  (%r8),  %xmm0
        vmulsd  (%rsi), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm1, %xmm1
        add     $8, %r8
        add     $8, %rsi
        dec     %rdi
        jne     .Lkscloop

.Lkreduce:                              /* horizontal sum of accumulators  */
        vaddpd      %ymm4, %ymm2, %ymm2
        vaddpd      %ymm5, %ymm3, %ymm3
        vaddpd      %ymm2, %ymm3, %ymm3
        vextractf128 $1, %ymm3, %xmm0
        vaddpd      %xmm3, %xmm0, %xmm0
        vhaddpd     %xmm0, %xmm0, %xmm0     /* dot in xmm0, lane 0      */
        vaddsd      %xmm1, %xmm0, %xmm0     /* add scalar-tail part     */

        /* C[i][j] = alpha*dot + beta*C[i][j] */
        vmulsd  %xmm10, %xmm0, %xmm0    /* alpha * dot                     */
        vmovsd  (%r11,%rcx,8), %xmm2    /* C[i][j]                         */
        vmulsd  %xmm11, %xmm2, %xmm2    /* beta * C[i][j]                  */
        vaddsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r11,%rcx,8)

        lea     (%r9,%rbx,8), %r9       /* advance to next row of A        */
        inc     %rcx                    /* ++j                             */
        cmp     %r14, %rcx
        jbe     .Linner                 /* continue while j <= i           */

        lea     (%r10,%rbx,8), %r10     /* advance to next row of A (i+1)  */
        lea     (%r11,%r15,8), %r11     /* advance to next row of C (i+1)  */
        inc     %r14                    /* ++i                             */
        jmp     .Louter

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
