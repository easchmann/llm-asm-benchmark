/*
 * long lu(long n, double *A, long *ipiv)
 *
 * In-place LU factorisation with partial pivoting.
 * A: n x n, row major, A[i*n + j] in A(%rsi) + (i*n + j)*8.
 * ipiv: n entries, ipiv[k] = pivot row selected for column k.
 * Returns k + 1 for the first column with an all-zero pivot
 * (largest |entry| in rows k..n-1 is 0), or 0 if none.
 *
 * System V AMD64, GNU assembler, AT&T syntax.
 * Uses SSE2 for scalar math, AVX for the row update inner loop.
 * No external calls.
 */
    .text
    .p2align 4
    .globl  lu
    .type   lu, @function
lu:
    push    %rbp
    push    %rbx
    push    %r12

    /* %rdi = n, %rsi = A, %rdx = ipiv (all preserved across the whole run) */
    xorpd   %xmm0, %xmm0                /* xmm0 = 0.0 */
    xor     %eax, %eax                  /* result: 0 = no zero-pivot column yet */
    xor     %r8d, %r8d                  /* k = 0 */

.Lk_loop:
    cmp     %rdi, %r8
    jae     .Ldone

    /* r10 = &A[k][k] */
    mov     %r8, %rax
    imul    %rdi, %rax
    add     %r8, %rax
    lea     (%rsi,%rax,8), %r10

    /* ---- pivot search: p = argmax |A[i][k]| over i in [k, n), first max ---- */
    movsd   (%r10), %xmm3
    andpd   .LCabs(%rip), %xmm3         /* xmm3 = |A[k][k]| = best so far */
    mov     %r8, %r9                    /* p = k */
    lea     1(%r8), %rcx                /* i = k + 1 */
.Lfind:
    cmp     %rdi, %rcx
    jae     .Lfind_done
    mov     %rcx, %rax
    imul    %rdi, %rax
    add     %r8, %rax
    lea     (%rsi,%rax,8), %r11         /* r11 = &A[i][k] */
    movsd   (%r11), %xmm5
    andpd   .LCabs(%rip), %xmm5         /* |candidate| */
    ucomisd %xmm3, %xmm5
    jbe     .Lfind_next                 /* strictly greater wins -> first max kept */
    movapd  %xmm5, %xmm3
    mov     %rcx, %r9                   /* p = i */
.Lfind_next:
    inc     %rcx
    jmp     .Lfind
.Lfind_done:

    mov     %r9, (%rdx,%r8,8)           /* ipiv[k] = p */

    /* ---- zero pivot: note first such column, skip swap/divide/update ---- */
    ucomisd %xmm0, %xmm3
    jne     .Lhave_pivot
    test    %eax, %eax
    jnz     .Lres_set
    lea     1(%r8), %eax                /* result = k + 1 (once) */
.Lres_set:
    inc     %r8
    jmp     .Lk_loop

.Lhave_pivot:
    /* ---- swap rows k and p over their full length when p != k ---- */
    cmp     %r8, %r9
    je      .Lnoswap
    mov     %r8, %rax
    imul    %rdi, %rax
    lea     (%rsi,%rax,8), %r10         /* r10 = row k */
    mov     %r9, %rax
    imul    %rdi, %rax
    lea     (%rsi,%rax,8), %r11         /* r11 = row p */
    xor     %ecx, %ecx
.Lswap:
    cmp     %rdi, %rcx
    jae     .Lnoswap
    movsd   (%r10,%rcx,8), %xmm5
    movsd   (%r11,%rcx,8), %xmm3
    movsd   %xmm5, (%r11,%rcx,8)
    movsd   %xmm3, (%r10,%rcx,8)
    inc     %rcx
    jmp     .Lswap
.Lnoswap:

    /* ---- recompute &A[k][k] and load the pivot ---- */
    mov     %r8, %rax
    imul    %rdi, %rax
    add     %r8, %rax
    lea     (%rsi,%rax,8), %r10
    movsd   (%r10), %xmm4               /* xmm4 = pivot = A[k][k] */

    /* rbx = number of columns to update = n - k - 1 (constant per column k) */
    mov     %rdi, %rbx
    sub     %r8, %rbx
    dec     %rbx

    /* ---- elimination over rows i = k+1 .. n-1 ---- */
    lea     1(%r8), %r12                /* i = k + 1 */
.Lelim:
    cmp     %rdi, %r12
    jae     .Lelim_done
    mov     %r12, %rax
    imul    %rdi, %rax
    add     %r8, %rax
    lea     (%rsi,%rax,8), %r11         /* r11 = &A[i][k] */

    /* factor = A[i][k] / pivot, stored in place as the L entry */
    movsd   (%r11), %xmm2
    divsd   %xmm4, %xmm2
    movsd   %xmm2, (%r11)
    vbroadcastsd (%r11), %ymm7           /* ymm7 = factor broadcast */
    add     $8, %r11                    /* r11 = &A[i][k+1] */
    lea     8(%r10), %r9                /* r9  = &A[k][k+1] */

    /* 4-wide AVX loop: A[i][j] -= factor * A[k][j] */
    mov     %rbx, %rax
    and     $-4, %rax
    jz      .Lsca
    shr     $2, %rax                    /* number of full vectors */
.Lvec:
    vmovupd (%r9), %ymm5                /* row k */
    vmulpd  %ymm7, %ymm5, %ymm5         /* factor * row k */
    vmovupd (%r11), %ymm6               /* row i */
    vsubpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r11)
    add     $32, %r9
    add     $32, %r11
    dec     %rax
    jnz     .Lvec
.Lsca:
    /* scalar remainder: rbx & 3 elements */
    mov     %rbx, %rcx
    and     $3, %rcx
    jz      .Lrow_next
.Lscaloop:
    movsd   (%r9), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   (%r11), %xmm6
    subsd   %xmm5, %xmm6
    movsd   %xmm6, (%r11)
    add     $8, %r9
    add     $8, %r11
    dec     %rcx
    jnz     .Lscaloop
.Lrow_next:
    inc     %r12
    jmp     .Lelim
.Lelim_done:
    inc     %r8
    jmp     .Lk_loop

.Ldone:
    vzeroupper
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   lu, .-lu

    .section .rodata.cst16,"a",@progbits
    .p2align 4
.LCabs:
    .quad 0x7fffffffffffffff            /* |x| masks, low/high lane */
    .quad 0x7fffffffffffffff
