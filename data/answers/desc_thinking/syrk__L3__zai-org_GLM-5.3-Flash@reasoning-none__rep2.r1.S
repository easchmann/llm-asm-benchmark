/* call-id: 207753 */
/*
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 *   C := beta*C + alpha*A*A', restricted to the lower triangle of C
 *   (including the diagonal); entries with j > i are left untouched.
 *
 *   C : n x n, row major       C[i][j] at C + (i*n + j)
 *   A : n x m, row major       A[i][k] at A + (i*m + k)
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI.
 * Uses AVX (VEX encodings only; no AVX-512, no FMA, no calls).
 *
 * Register usage:
 *   rbx = n           r12 = i (row index)     r10 = &A[i][0]
 *   r13 = m           r9  = &C[i][0]          r11 = &A[j][0]
 *   r14 = C           rdi = &C[i][j]          rbp = 8*m (A row stride)
 *   r15 = A           ymm0 = alpha4, ymm1 = beta4, ymm4/5 accumulators
 */

        .text
        .p2align 4
        .globl  syrk
        .type   syrk, @function
syrk:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %rbx              /* n */
        mov     %rsi, %r13              /* m */
        mov     %rdx, %r14              /* C */
        mov     %rcx, %r15              /* A */

        mov     %r13, %rbp
        shl     $3, %rbp                /* rbp = m*8 : byte stride between A rows */

        /* ymm0 = alpha broadcast to all lanes */
        vmovddup %xmm0, %xmm0
        vinsertf128 $1, %xmm0, %ymm0, %ymm0
        /* ymm1 = beta broadcast to all lanes */
        vmovddup %xmm1, %xmm1
        vinsertf128 $1, %xmm1, %ymm1, %ymm1

        xor     %r12d, %r12d            /* i = 0 */
.Lrow_loop:
        cmp     %r12, %rbx              /* i >= n ? -> done */
        jle     .Ldone

        mov     %r12, %rax
        imul    %rbx, %rax              /* i*n */
        lea     (%r14,%rax,8), %r9      /* r9 = &C[i][0] */

        mov     %r12, %rax
        imul    %r13, %rax              /* i*m */
        lea     (%r15,%rax,8), %r10     /* r10 = &A[i][0] */

        mov     %r15, %r11              /* r11 = &A[j][0], starting at j = 0 */
        mov     %r9, %rdi               /* rdi = &C[i][j] */
        xor     %ecx, %ecx              /* j = 0 */

.Lcol_loop:
        /* ---- compute dot = sum_k A[i][k]*A[j][k] into low lane of ymm4 ---- */
        mov     %r10, %rdx              /* run pointer over row i of A */
        mov     %r11, %rsi              /* run pointer over row j of A */
        vxorpd  %ymm4, %ymm4, %ymm4     /* accumulator (blocks of 8) */
        vxorpd  %ymm5, %ymm5, %ymm5     /* second accumulator for ILP  */

        mov     %r13, %rax
        shr     $3, %rax                /* number of 8-double blocks */
        test    %rax, %rax
        jz      .Lhadd

.Lvec8:
        vmovupd (%rdx), %ymm2
        vmovupd (%rsi), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4
        vmovupd 32(%rdx), %ymm2
        vmovupd 32(%rsi), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm7
        vaddpd  %ymm7, %ymm5, %ymm5
        add     $64, %rdx
        add     $64, %rsi
        dec     %rax
        jne     .Lvec8
        vaddpd  %ymm5, %ymm4, %ymm4     /* merge the two accumulators */

.Lhadd:
        /* horizontal reduction of ymm4 -> scalar in low lane of xmm4 */
        vextractf128 $1, %ymm4, %xmm5
        vaddpd  %xmm5, %xmm4, %xmm4
        vhaddpd %xmm4, %xmm4, %xmm4     /* full 4-lane sum in xmm4[63:0] */

        /* scalar remainder for m & 7 remaining elements */
        mov     %r13, %rax
        and     $7, %rax
        jz      .Lupd
        mov     %r13, %rdx
        and     $-8, %rdx               /* first index not covered by blocks */
        shl     $3, %rdx                /* -> byte offset */
        lea     (%r10,%rdx,1), %rsi     /* rsi = &A[i][m&~7] */
        lea     (%r11,%rdx,1), %rdx     /* rdx = &A[j][m&~7] */
.Ltail:
        vmovsd  (%rsi), %xmm6
        vmulsd  (%rdx), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm4, %xmm4
        add     $8, %rsi
        add     $8, %rdx
        dec     %rax
        jne     .Ltail

.Lupd:
        /* ---- C[i][j] = beta*C[i][j] + alpha*dot ---- */
        vmovsd  (%rdi), %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5     /* * beta */
        vmulsd  %xmm4, %xmm0, %xmm6     /* alpha * dot */
        vaddsd  %xmm5, %xmm6, %xmm6
        vmovsd  %xmm6, (%rdi)           /* store (only for j <= i) */

        add     $8, %rdi                /* next element of C row i  */
        add     %rbp, %r11              /* next row of A (j -> j+1) */
        inc     %rcx
        cmp     %r12, %rcx              /* j <= i ? */
        jle     .Lcol_loop

        inc     %r12
        jmp     .Lrow_loop

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   syrk, .-syrk
