/*  lu(long n, double *A, long *ipiv)
 *
 * In-place LU factorization with partial pivoting for a row-major n x n
 * matrix A (element (i,j) lives at A[i*n + j]).  ipiv receives the pivot
 * indices (0 based).  Returns info: 0, or k+1 if U(k,k) was zero.
 *
 * System V AMD64:  n -> %rdi, A -> %rsi, ipiv -> %rdx, result -> %rax
 *
 * Registers:
 *   r15 = n                  r13 = ipiv
 *   r14 = A                  r12 = info
 *    r8 = address of row k    r9 = row stride = 8*n
 *    rbx = k                  rbp = p (pivot row) / scratch counter
 *
 * Only SSE2 / AVX instructions are used (128- and 256-bit, VEX encoded).
 */

        .text
        .globl  lu
        .type   lu, @function
        .p2align 4
lu:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              /* r15 = n                 */
        movq    %rsi, %r14              /* r14 = A                 */
        movq    %rdx, %r13              /* r13 = ipiv              */
        xorl    %r12d, %r12d            /* r12 = info = 0          */

        /* xmm12 = 0x7fff...ffff  (fabs mask), xmm13 = 0.0 */
        vpcmpeqd %xmm12, %xmm12, %xmm12
        vpsrlq   $1, %xmm12, %xmm12
        vxorpd   %xmm13, %xmm13, %xmm13

        leaq    (,%r15,8), %r9          /* r9 = 8*n  (row stride)  */
        movq    %r14, %r8               /* r8 = address of row k   */
        xorl    %ebx, %ebx              /* rbx = k = 0             */

        .p2align 4
L_k:
        cmpq    %r15, %rbx              /* k >= n ?                */
        jge     L_done

        /*---------------- pivot search in column k ----------------*/
        movq    %rbx, %rbp              /* p = k                    */
        leaq    (%r8,%rbx,8), %rcx      /* rcx = &A[k][k]           */
        vmovsd  (%rcx), %xmm0           /* xmm0 = A[k][k] (pivot)   */
        vandpd  %xmm12, %xmm0, %xmm1    /* xmm1 = |A[k][k]|         */

        leaq    1(%rbx), %rdi           /* rdi = i = k+1            */
        leaq    (%rcx,%r9), %rsi        /* rsi = &A[i][k]           */
        cmpq    %r15, %rdi
        jge     L_piv_done

        .p2align 4
L_piv:
        vmovsd  (%rsi), %xmm2           /* xmm2 = A[i][k]           */
        vandpd  %xmm12, %xmm2, %xmm3    /* xmm3 = |A[i][k]|         */
        vucomisd %xmm1, %xmm3           /* |A[i][k]| ? |A[p][k]|    */
        jbe     L_piv_next              /* skip unless strictly >   */
        movq    %rdi, %rbp              /* p = i                    */
        vmovapd %xmm2, %xmm0            /* keep A[p][k]             */
        vmovapd %xmm3, %xmm1            /* keep |A[p][k]|           */
L_piv_next:
        addq    %r9, %rsi
        incq    %rdi
        cmpq    %r15, %rdi
        jl      L_piv
L_piv_done:

        movq    %rbp, (%r13,%rbx,8)     /* ipiv[k] = p              */

        /*--------------- A[p][k] != 0.0 ? -------------------------*/
        vucomisd %xmm13, %xmm0          /* A[p][k] ? 0.0            */
        jp      L_nonzero               /* NaN -> "!= 0"            */
        je      L_iszero                /* +0.0 / -0.0 -> "== 0"    */

L_nonzero:
        /*--------- swap whole rows k and p -----------------------*/
        cmpq    %rbx, %rbp
        je      L_no_swap
        movq    %rbp, %rax
        subq    %rbx, %rax
        imulq   %r9, %rax
        addq    %r8, %rax               /* rax = &A[p][0]           */
        movq    %r15, %rcx              /* count = n                */
        movq    %r8, %rsi               /* rsi = &A[k][0]           */
L_swap4:
        cmpq    $4, %rcx
        jl      L_swap2
        vmovupd (%rsi), %ymm4
        vmovupd (%rax), %ymm5
        vmovupd %ymm4, (%rax)
        vmovupd %ymm5, (%rsi)
        addq    $32, %rsi
        addq    $32, %rax
        subq    $4, %rcx
        jmp     L_swap4
L_swap2:
        cmpq    $2, %rcx
        jl      L_swap1
        vmovupd (%rsi), %xmm4
        vmovupd (%rax), %xmm5
        vmovupd %xmm4, (%rax)
        vmovupd %xmm5, (%rsi)
        addq    $16, %rsi
        addq    $16, %rax
        subq    $2, %rcx
L_swap1:
        testq   %rcx, %rcx
        jz      L_no_swap
        vmovsd  (%rsi), %xmm4
        vmovsd  (%rax), %xmm5
        vmovsd  %xmm4, (%rax)
        vmovsd  %xmm5, (%rsi)
L_no_swap:

        /*--------- A[i][k] /= A[k][k]  (xmm0 = A[k][k]) -----------*/
        leaq    1(%rbx), %rdi           /* i = k+1                  */
        cmpq    %r15, %rdi
        jge     L_upd
        leaq    (%r8,%rbx,8), %rsi
        addq    %r9, %rsi               /* rsi = &A[k+1][k]         */
        movq    %r15, %rcx
        subq    %rdi, %rcx              /* rcx = n-(k+1)            */
L_div:
        vmovsd  (%rsi), %xmm2
        vdivsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi)
        addq    %r9, %rsi
        decq    %rcx
        jnz     L_div
        jmp     L_upd

L_iszero:
        testq   %r12, %r12              /* info already set?        */
        jne     L_upd
        leaq    1(%rbx), %r12           /* info = k + 1             */

        /*--------- trailing update: A[i][j] -= A[i][k]*A[k][j] ---*/
L_upd:
        leaq    1(%rbx), %rdi           /* rdi = i = k+1            */
        movq    %r15, %rbp
        subq    %rdi, %rbp              /* rbp = count = n-k-1      */
        testq   %rbp, %rbp
        jle     L_next

        leaq    8(%r8,%rbx,8), %r10     /* r10 = &A[k][k+1]         */
        leaq    (%r8,%rbx,8), %r11
        addq    %r9, %r11               /* r11 = &A[i][k]           */

        .p2align 4
L_i:
        vbroadcastsd (%r11), %ymm0      /* m = A[i][k] in all lanes */
        movq    %r10, %rax              /* row k tail pointer       */
        leaq    8(%r11), %rdx           /* row i tail pointer       */
        movq    %rbp, %rcx              /* elements to update       */
L_j4:
        cmpq    $4, %rcx
        jl      L_j2
        vmovupd (%rax), %ymm2
        vmovupd (%rdx), %ymm3
        vmulpd  %ymm0, %ymm2, %ymm2
        vsubpd  %ymm2, %ymm3, %ymm3
        vmovupd %ymm3, (%rdx)
        addq    $32, %rax
        addq    $32, %rdx
        subq    $4, %rcx
        jmp     L_j4
L_j2:
        cmpq    $2, %rcx
        jl      L_j1
        vmovupd (%rax), %xmm2
        vmovupd (%rdx), %xmm3
        vmulpd  %xmm0, %xmm2, %xmm2
        vsubpd  %xmm2, %xmm3, %xmm3
        vmovupd %xmm3, (%rdx)
        addq    $16, %rax
        addq    $16, %rdx
        subq    $2, %rcx
L_j1:
        testq   %rcx, %rcx
        jz      L_inext
        vmovsd  (%rax), %xmm2
        vmovsd  (%rdx), %xmm3
        vmulsd  %xmm0, %xmm2, %xmm2
        vsubsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%rdx)
L_inext:
        addq    %r9, %r11               /* next row of column k     */
        incq    %rdi
        cmpq    %r15, %rdi
        jl      L_i

L_next:
        addq    %r9, %r8                /* advance row k base       */
        incq    %rbx                    /* ++k                      */
        jmp     L_k

L_done:
        movq    %r12, %rax              /* return info              */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   lu, .-lu

        .section .note.GNU-stack,"",@progbits
