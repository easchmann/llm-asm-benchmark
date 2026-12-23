/*
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 * Symmetric rank-k update of the lower triangle (including the diagonal) of
 * the n x n matrix C with the n x m matrix A (both row-major):
 *
 *   for all 0 <= j <= i < n:
 *       C[i][j] = beta * C[i][j] + alpha * sum_{k=0}^{m-1} A[i][k] * A[j][k]
 *
 * Entries of C above the diagonal are neither read nor written.
 *
 * For every row i, C[i][j] = beta*C[i][j] + alpha * dot(row_i(A), row_j(A))
 * is computed with AVX (4 x 4-lane accumulators + scalar tail), then stored.
 * That value equals the reference loop nest (within standard summation
 * reassociation) because C and A do not overlap, so every element of C is
 * read once and written exactly once.
 *
 * GNU assembler, AT&T syntax, x86-64 System V ABI.
 * Uses AVX/SSE2 (no FMA3, no AVX-512), does not call any other function.
 */

        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4
syrk:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        /* ------------------------------------------------------------------
         * Inputs: rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
         *
         * Persistent registers:
         *   rbp = n                 r8  = n*8   (row stride of C)
         *   r9  = A (base)          r15 = m*8   (row stride of A)
         *   r10 = m/16              rsi = m mod 16
         *   r12 = &C[i][0]          r13 = &A[i][0]
         *   r14 = &A[j][0]          rdi = &C[i][j]
         *   rbx = i                 r11 = remaining j iterations
         *   xmm8 = alpha            xmm9 = beta
         * ------------------------------------------------------------------ */
        vmovaps %xmm0, %xmm8            /* alpha */
        vmovaps %xmm1, %xmm9            /* beta  */
        mov     %rdi, %rbp              /* n     */
        mov     %rdx, %r12              /* &C[0][0] */
        mov     %rcx, %r13              /* &A[0][0] */
        mov     %rcx, %r9               /* A     */

        mov     %rdi, %r8
        shl     $3, %r8                 /* r8  = n*8 */
        mov     %rsi, %r15
        shl     $3, %r15                /* r15 = m*8 */
        mov     %rsi, %r10
        shr     $4, %r10                /* r10 = m/16  (number of 16-double chunks) */
        and     $15, %esi               /* rsi = m mod 16 (leftover elements)       */

        xor     %ebx, %ebx              /* i = 0 */

.Li_loop:
        mov     %r9, %r14               /* r14 = &A[j][0], restart at A every row */
        mov     %r12, %rdi              /* rdi = &C[i][0] */
        mov     %rbx, %r11              /* row i has i+1 elements */

        .p2align 4
.Lj_loop:
        /* ---- dot product of A row i with A row j (m doubles) ---- */
        vxorpd  %ymm0, %ymm0, %ymm0     /* vector accumulator 1 */
        vxorpd  %ymm1, %ymm1, %ymm1     /* vector accumulator 2 */
        vxorpd  %ymm2, %ymm2, %ymm2     /* vector accumulator 3 */
        vxorpd  %ymm3, %ymm3, %ymm3     /* vector accumulator 4 */
        vxorpd  %xmm6, %xmm6, %xmm6     /* scalar accumulator for the tail */

        mov     %r13, %rax              /* rax walks A row i */
        mov     %r14, %rdx              /* rdx walks A row j */
        mov     %r10, %rcx              /* full chunks of 16 doubles */
        test    %rcx, %rcx
        je      .Ltail

        .p2align 5
.Lvec_loop:
        vmovupd    (%rax), %ymm4
        vmulpd     (%rdx), %ymm4, %ymm4
        vaddpd     %ymm4, %ymm0, %ymm0
        vmovupd  32(%rax), %ymm4
        vmulpd   32(%rdx), %ymm4, %ymm4
        vaddpd   %ymm4, %ymm1, %ymm1
        vmovupd  64(%rax), %ymm4
        vmulpd   64(%rdx), %ymm4, %ymm4
        vaddpd   %ymm4, %ymm2, %ymm2
        vmovupd  96(%rax), %ymm4
        vmulpd   96(%rdx), %ymm4, %ymm4
        vaddpd   %ymm4, %ymm3, %ymm3
        add     $128, %rax
        add     $128, %rdx
        dec     %rcx
        jne     .Lvec_loop

.Ltail:                                 /* m mod 16 trailing elements */
        test    %rsi, %rsi
        je      .Lreduce
        mov     %rsi, %rcx
.Lblock_tail:                           /* process 4 at a time while >= 4 remain */
        cmp     $4, %rcx
        jb      .Lscalar
        vmovupd (%rax), %ymm4
        vmulpd  (%rdx), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        add     $32, %rax
        add     $32, %rdx
        sub     $4, %rcx
        jnz     .Lblock_tail
        jmp     .Lreduce
.Lscalar:                               /* final 1..3 elements */
        vmovsd  (%rax), %xmm5
        vmulsd  (%rdx), %xmm5, %xmm5
        vaddsd  %xmm5, %xmm6, %xmm6
        add     $8, %rax
        add     $8, %rdx
        dec     %rcx
        jne     .Lscalar

.Lreduce:                               /* horizontal sum -> dot in xmm0 */
        vextractf128 $0x1, %ymm0, %xmm4
        vaddpd   %xmm4, %xmm0, %xmm0
        vextractf128 $0x1, %ymm1, %xmm5
        vaddpd   %xmm5, %xmm1, %xmm1
        vextractf128 $0x1, %ymm2, %xmm4
        vaddpd   %xmm4, %xmm2, %xmm2
        vextractf128 $0x1, %ymm3, %xmm5
        vaddpd   %xmm5, %xmm3, %xmm3
        vaddpd   %xmm1, %xmm0, %xmm0
        vaddpd   %xmm2, %xmm0, %xmm0
        vaddpd   %xmm3, %xmm0, %xmm0
        vaddsd   %xmm6, %xmm0, %xmm0    /* + scalar tail sum */
        vhaddpd  %xmm0, %xmm0, %xmm0    /* full dot product in lane 0 */

        /* C[i][j] = alpha * dot(A row i, A row j) + beta * C[i][j] */
        vmulsd  %xmm8, %xmm0, %xmm0     /* * alpha */
        vmovsd  (%rdi), %xmm6           /* load C[i][j] */
        vmulsd  %xmm9, %xmm6, %xmm6     /* * beta  */
        vaddsd  %xmm6, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)           /* store C[i][j] */

        add     $8, %rdi                /* next C element */
        add     %r15, %r14              /* next A row j   */
        dec     %r11
        jns     .Lj_loop

        add     %r8, %r12               /* next C row */
        add     %r15, %r13              /* next A row */
        inc     %rbx
        cmp     %rbp, %rbx
        jb      .Li_loop

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
