/* void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
 *          double *tmp, const double *A, const double *B, const double *C,
 *          double *D)
 *
 * tmp = alpha * A * B        (A: ni x nk, B: nk x nj, tmp: ni x nj)
 * D   = beta * D + tmp * C   (C: nj x nl, D: ni x nl)
 *
 * Fix vs. previous version: the inner k-loops previously walked one
 * operand downward and the other upward, so A[i,m] got paired with
 * B[m',j] for m+m' = nk-1 instead of with B[m,j].  Both pointers now
 * advance together (same k for both operands).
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
        push    %r10
        push    %r11            /* 8 pushes: B,C,D args now at 72,80,88(%rsp) */

        /* Save arguments */
        mov     %rdi, (%rsp)            /* ni */
        mov     %rcx, 8(%rsp)           /* nl */
        mov     %rsi, %rbx              /* rbx = nj */
        mov     %rdx, %rbp              /* rbp = nk */
        mov     %r8,  %r12              /* r12 = tmp base */
        mov     %r9,  %r13              /* r13 = A row pointer */

        mov     %rbx, %r10
        shl     $3, %r10                /* r10 = nj*8 (B/tmp row stride) */
        mov     %rbp, %rsi
        shl     $3, %rsi                /* rsi = nk*8 (A row stride) */
        mov     72(%rsp), %rdi          /* rdi = B base */
        mov     %r12, %r14              /* r14 = tmp row pointer */
        mov     (%rsp), %r15            /* r15 = i counter */

/* ---- Loop 1: tmp[i,j] = alpha * sum_k A[i,k]*B[k,j] ---- */
.Li1:
        xor     %eax, %eax              /* j = 0 */
.Lj1:
        xorps   %xmm3, %xmm3            /* accumulator = 0 */
        lea     (%rdi,%rax,8), %r11     /* r11 = &B[0, j] */
        mov     %r13, %rdx              /* rdx = &A[i, 0] */
        mov     %rbp, %rcx              /* k counter = nk */
.Lk1:
        movsd   (%rdx), %xmm4           /* A[i, k] */
        mulsd   (%r11), %xmm4           /* * B[k, j] */
        addsd   %xmm4, %xmm3
        add     $8, %rdx                /* next A element (k+1) */
        add     %r10, %r11              /* next B row (k+1), same column */
        dec     %rcx
        jnz     .Lk1
        mulsd   %xmm0, %xmm3            /* * alpha */
        movsd   %xmm3, (%r14,%rax,8)    /* tmp[i, j] */
        inc     %rax
        cmp     %rbx, %rax
        jl      .Lj1
        add     %rsi, %r13              /* next row of A */
        add     %r10, %r14              /* next row of tmp */
        dec     %r15
        jnz     .Li1

/* ---- Loop 2: D[i,j] = beta*D[i,j] + sum_k tmp[i,k]*C[k,j] ---- */
        mov     (%rsp), %r15            /* r15 = i counter */
        mov     88(%rsp), %r13          /* r13 = D row pointer */
        mov     80(%rsp), %r14          /* r14 = C base */
        mov     8(%rsp), %rsi
        shl     $3, %rsi                /* rsi = nl*8 (C/D row stride) */
        mov     8(%rsp), %rbp           /* rbp = nl (j loop bound) */
        mov     %r12, %r11              /* r11 = tmp row pointer */
.Li2:
        xor     %eax, %eax              /* j = 0 */
.Lj2:
        movsd   (%r13,%rax,8), %xmm2    /* D[i, j] */
        mulsd   %xmm1, %xmm2            /* * beta */
        lea     (%r14,%rax,8), %rdx     /* rdx = &C[0, j] */
        mov     %r11, %r9               /* r9 = &tmp[i, 0] */
        mov     %rbx, %rcx              /* k counter = nj */
.Lk2:
        movsd   (%r9), %xmm3            /* tmp[i, k] */
        mulsd   (%rdx), %xmm3           /* * C[k, j] */
        addsd   %xmm3, %xmm2
        add     $8, %r9                 /* next tmp element (k+1) */
        add     %rsi, %rdx              /* next C row (k+1), same column */
        dec     %rcx
        jnz     .Lk2
        movsd   %xmm2, (%r13,%rax,8)    /* D[i, j] = result */
        inc     %rax
        cmp     %rbp, %rax
        jl      .Lj2
        add     %r10, %r11              /* next row of tmp */
        add     %rsi, %r13              /* next row of D */
        dec     %r15
        jnz     .Li2

        pop     %r11
        pop     %r10
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   mm2, .-mm2
