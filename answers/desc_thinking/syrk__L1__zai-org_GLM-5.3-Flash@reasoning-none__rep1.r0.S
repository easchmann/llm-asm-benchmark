/*
 * syrk.S -- rank-k update (SYRK) of the lower triangle of C.
 *
 *   void syrk(long n, long m, double alpha, double beta, double *C,
 *             const double *A)
 *
 *   for i in 0..n-1:
 *     for j in 0..i:
 *       C[i][j] = beta * C[i][j] + alpha * sum_{k=0..m-1} A[i][k] * A[j][k]
 *
 * C is an n x n matrix, A is an n x m matrix, both row-major
 * (element (i,j) of an n-column matrix is at index i*n + j).
 * C is read and written; only entries with j <= i are modified,
 * entries above the diagonal are left untouched.  n, m >= 1.
 *
 * ISA: AVX / AVX2 (+ FMA3, which always accompanies AVX2).
 * No AVX-512, no calls to other functions.
 * GNU assembler, AT&T syntax, System V AMD64 Linux ABI.
 */

        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 5
syrk:
        /* args: n=rdi  m=rsi  alpha=xmm0  beta=xmm1  C=rdx  A=rcx */
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r12              /* r12 = n                           */
        mov     %rdx, %r14              /* r14 = C                           */
        mov     %rcx, %r15              /* r15 = A                           */
        mov     %rsi, %rax
        shl     $3, %rax
        mov     %rax, %rbx              /* rbx = m*8  (A row stride, bytes)  */
        mov     %r12, %rax
        shl     $3, %rax
        mov     %rax, %rbp              /* rbp = n*8  (C row stride, bytes)  */
        mov     %rbx, %r13
        and     $-32, %r13              /* r13 = bytes of a row covered by
                                           whole 4-double blocks            */
        vmovaps %xmm0, %xmm9            /* xmm9  = alpha                     */
        vmovaps %xmm1, %xmm10           /* xmm10 = beta                      */

        xor     %r8d, %r8d              /* i = 0                             */
        .p2align 4
.Li_loop:
        /* ---- setup for row i ---- */
        mov     %r8, %rax
        imul    %rbx, %rax
        lea     (%r15,%rax,1), %rsi     /* rsi = &A[i][0]                    */
        lea     (%rsi,%rbx,1), %rdx     /* rdx = &A[i][m] (scalar tail end)  */
        lea     (%rsi,%r13,1), %rdi     /* rdi = end of vector part, row i   */
        mov     %r8, %rax
        imul    %rbp, %rax
        lea     (%r14,%rax,1), %r9      /* r9  = &C[i][0]                    */
        mov     %r15, %r11              /* r11 = &A[j][0], j = 0             */
        xor     %ecx, %ecx              /* j = 0                             */

        .p2align 4
.Lj_loop:
        mov     %rsi, %r10              /* r10 = scan pointer in row i       */
        vxorpd  %ymm0, %ymm0, %ymm0     /* four dot-product accumulators     */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm11, %ymm11, %ymm11

        lea     -128(%rdi), %rax
        .p2align 4
.Lkv4:                                  /* four blocks (32 bytes) per pass   */
        cmp     %rax, %r10
        ja      .Lkv1
        vmovupd    (%r10), %ymm3
        vmovupd    (%r11), %ymm4
        vfmadd231pd %ymm3, %ymm4, %ymm0
        vmovupd    32(%r10), %ymm3
        vmovupd    32(%r11), %ymm4
        vfmadd231pd %ymm3, %ymm4, %ymm1
        vmovupd    64(%r10), %ymm3
        vmovupd    64(%r11), %ymm4
        vfmadd231pd %ymm3, %ymm4, %ymm2
        vmovupd    96(%r10), %ymm3
        vmovupd    96(%r11), %ymm4
        vfmadd231pd %ymm3, %ymm4, %ymm11
        add     $128, %r10
        add     $128, %r11
        jmp     .Lkv4

        .p2align 4
.Lkv1:                                  /* single 32-byte block              */
        cmp     %rdi, %r10
        jae     .Lktail
        vmovupd    (%r10), %ymm3
        vmovupd    (%r11), %ymm4
        vfmadd231pd %ymm3, %ymm4, %ymm0
        add     $32, %r10
        add     $32, %r11
        jmp     .Lkv1

        .p2align 4
.Lktail:                                /* 0..3 leftover products, scalar    */
        vxorpd  %xmm7, %xmm7, %xmm7
.Lkt2:
        cmp     %rdx, %r10
        jae     .Lkfin
        vmovsd  (%r10), %xmm8
        vmulsd  (%r11), %xmm8, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7
        add     $8, %r10
        add     $8, %r11
        jmp     .Lkt2

.Lkfin:                                 /* horizontal reduction              */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm11, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm5
        vaddpd  %xmm5, %xmm0, %xmm5     /* [b0+b2, b1+b3]                    */
        vunpckhpd %xmm5, %xmm5, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5     /* all four lanes                    */
        vaddsd  %xmm7, %xmm5, %xmm5     /* plus scalar remainder             */

        /* C[i][j] = beta*C[i][j] + alpha*dot */
        vmovsd  (%r9), %xmm8
        vmulsd  %xmm10, %xmm8, %xmm8
        vfmadd231sd %xmm9, %xmm5, %xmm8
        vmovsd  %xmm8, (%r9)

        add     $8, %r9                 /* next column j of C row i          */
        /* r11 already points at &A[j][m] == &A[j+1][0] after the k loops,
           so the next j iteration starts scanning row j+1 directly. */
        inc     %rcx
        cmp     %r8, %rcx
        jle     .Lj_loop                /* while j <= i                      */

        inc     %r8
        cmp     %r12, %r8
        jl      .Li_loop                /* while i < n                       */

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
