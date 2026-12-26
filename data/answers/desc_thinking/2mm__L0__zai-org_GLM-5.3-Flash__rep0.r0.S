/* void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
 *          double *tmp, const double *A, const double *B, const double *C,
 *          double *D)
 *
 * tmp = alpha * A * B        (A: ni x nk, B: nk x nj, tmp: ni x nj)
 * D   = beta * D + tmp * C   (C: nj x nl, D: ni x nl)
 */
        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $16, %rsp               /* spill slots */

        /* Save arguments */
        mov     %rdi, (%rsp)            /* ni */
        mov     %rcx, 8(%rsp)           /* nl */
        mov     %rsi, %rbx              /* rbx = nj */
        mov     %rdx, %rbp              /* rbp = nk */
        mov     %r8,  %r12              /* r12 = tmp base */
        mov     %r8,  %r14              /* r14 = tmp row pointer */
        mov     %r9,  %r15              /* r15 = A row pointer */
        mov     72(%rsp), %rdi          /* rdi = B base */

        mov     %rbx, %r10
        shl     $3, %r10                /* r10 = nj*8 (B row stride) */
        mov     %rbp, %rsi
        shl     $3, %rsi                /* rsi = nk*8 (A row stride) */

        mov     (%rsp), %r13            /* r13 = i counter */

/* ---- Loop 1: tmp[i,j] = alpha * sum_k A[i,k]*B[k,j] ---- */
.Liloop1:
        lea     -8(%rdi,%r10), %r11     /* r11 = &B[0*nj + (nj-1)] */
        mov     %rbx, %rax              /* j counter = nj */
.Ljloop1:
        xorps   %xmm3, %xmm3            /* accumulator = 0 */
        mov     %rbp, %rcx              /* k counter = nk */
        mov     %r11, %rdx              /* rdx = &B[k_current, j] */
.Lkloop1:
        movsd   -8(%r15,%rcx,8), %xmm4  /* A[i, k] */
        mulsd   (%rdx), %xmm4           /* * B[k, j] */
        addsd   %xmm4, %xmm3
        add     %r10, %rdx              /* next row of B (same column) */
        dec     %rcx
        jnz     .Lkloop1
        mulsd   %xmm0, %xmm3            /* * alpha */
        movsd   %xmm3, -8(%r14,%rax,8)  /* tmp[i, j] */
        sub     $8, %r11                /* previous column of B */
        dec     %rax
        jnz     .Ljloop1
        add     %rsi, %r15              /* next row of A */
        add     %r10, %r14              /* next row of tmp */
        dec     %r13
        jnz     .Liloop1

/* ---- Loop 2: D[i,j] = beta*D[i,j] + sum_k tmp[i,k]*C[k,j] ---- */
        mov     (%rsp), %r13            /* r13 = i counter */
        mov     88(%rsp), %r15          /* r15 = D base */
        mov     8(%rsp), %rsi
        shl     $3, %rsi                /* rsi = nl*8 (C/D row stride) */
        mov     80(%rsp), %rdx          /* rdx = C base */
        mov     %r12, %r11              /* r11 = tmp row pointer */
        /* r15 now serves as D row pointer */ /* (already = D base) */
.Liloop2:
        lea     -8(%rdx,%rsi), %r14     /* r14 = &C[0*nl + (nl-1)] */
        mov     8(%rsp), %rax           /* j counter = nl */
.Ljloop2:
        movsd   -8(%r15,%rax,8), %xmm2  /* D[i, j] */
        mulsd   %xmm1, %xmm2            /* * beta */
        mov     %rbx, %rcx              /* k counter = nj */
        mov     %r14, %rbp              /* rbp = &C[k_current, j] */
.Lkloop2:
        movsd   -8(%r11,%rcx,8), %xmm3  /* tmp[i, k] */
        mulsd   (%rbp), %xmm3           /* * C[k, j] */
        addsd   %xmm3, %xmm2
        add     %rsi, %rbp              /* next row of C (same column) */
        dec     %rcx
        jnz     .Lkloop2
        movsd   %xmm2, -8(%r15,%rax,8)  /* D[i, j] = result */
        sub     $8, %r14                /* previous column of C */
        dec     %rax
        jnz     .Ljloop2
        add     %r10, %r11              /* next row of tmp */
        add     %rsi, %r15              /* next row of D */
        dec     %r13
        jnz     .Liloop2

        add     $16, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   mm2, .-mm2
