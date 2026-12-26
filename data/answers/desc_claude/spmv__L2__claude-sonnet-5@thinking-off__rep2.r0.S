/* call-id: 404130 */
/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * Arguments (System V AMD64):
 *   rdi = nrows
 *   rsi = ncols (unused directly, but kept)
 *   rdx = rowptr
 *   rcx = col
 *   r8  = val
 *   r9  = x
 *   y   = on stack at 8(%rbp) after prologue (7th integer arg)
 */

    .text
    .globl spmv
    .type spmv, @function

spmv:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* 7th argument (y) is on the stack at 16(%rbp) due to pushed rbp+return addr */
    mov     16(%rbp), %r10      /* r10 = y */

    /* Save arguments into stable registers */
    mov     %rdi, %r11          /* r11 = nrows */
    mov     %rdx, %r12          /* r12 = rowptr */
    mov     %rcx, %r13          /* r13 = col */
    mov     %r8,  %r14          /* r14 = val */
    mov     %r9,  %r15          /* r15 = x */

    xor     %rbx, %rbx          /* rbx = row index i = 0 */

    test    %r11, %r11
    jle     .Ldone

    /* load rowptr[0] once */
    mov     (%r12), %rax        /* rax = rowptr[i] (start), initial rowptr[0] */

.Lrow_loop:
    cmp     %rbx, %r11
    jle     .Ldone

    /* start = rax (already loaded), end = rowptr[i+1] */
    mov     8(%r12), %r9        /* end = rowptr[i+1] */
    /* rax currently holds rowptr[i] (start) */

    vxorpd  %xmm0, %xmm0, %xmm0   /* accumulator (scalar low lane) */
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    mov     %rax, %rcx          /* rcx = current nnz index (j) */
    mov     %r9, %r8            /* r8 = end */

    /* compute number of nonzeros */
    mov     %r8, %rdx
    sub     %rcx, %rdx          /* rdx = count */
    jle     .Lrow_done_init

    /* Process 4 at a time using AVX2 gather-like manual loads */
.Lnnz_loop4:
    cmp     $4, %rdx
    jl      .Lnnz_loop1

    /* load col indices j, j+1, j+2, j+3 */
    mov     (%r13,%rcx,8), %rsi
    mov     8(%r13,%rcx,8), %rdi
    mov     16(%r13,%rcx,8), %r9
    mov     24(%r13,%rcx,8), %rax

    /* load x[col] */
    vmovsd  (%r15,%rsi,8), %xmm4
    vmovsd  (%r15,%rdi,8), %xmm5
    vmovsd  (%r15,%r9,8), %xmm6
    vmovsd  (%r15,%rax,8), %xmm7

    /* load val[j..j+3] */
    vmovsd  (%r14,%rcx,8), %xmm8
    vmovsd  8(%r14,%rcx,8), %xmm9
    vmovsd  16(%r14,%rcx,8), %xmm10
    vmovsd  24(%r14,%rcx,8), %xmm11

    vmulsd  %xmm4, %xmm8, %xmm8
    vmulsd  %xmm5, %xmm9, %xmm9
    vmulsd  %xmm6, %xmm10, %xmm10
    vmulsd  %xmm7, %xmm11, %xmm11

    vaddsd  %xmm8, %xmm0, %xmm0
    vaddsd  %xmm9, %xmm1, %xmm1
    vaddsd  %xmm10, %xmm2, %xmm2
    vaddsd  %xmm11, %xmm3, %xmm3

    add     $4, %rcx
    sub     $4, %rdx
    jmp     .Lnnz_loop4

.Lnnz_loop1:
    test    %rdx, %rdx
    jle     .Lrow_done_init

.Lnnz_loop1_body:
    mov     (%r13,%rcx,8), %rsi      /* col index */
    vmovsd  (%r15,%rsi,8), %xmm4     /* x[col] */
    vmovsd  (%r14,%rcx,8), %xmm5     /* val[j] */
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    inc     %rcx
    dec     %rdx
    jnz     .Lnnz_loop1_body

.Lrow_done_init:
    /* sum the 4 partial accumulators */
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    vmovsd  %xmm0, (%r10,%rbx,8)    /* y[i] = sum */

    /* advance to next row: start for next row = end (r9 holds it, but we overwrote r9 in loop) */
    /* reload rowptr[i+1] as next start */
    inc     %rbx
    mov     %r8, %rax            /* next start = current end */
    add     $8, %r12             /* advance rowptr pointer by one element */
    jmp     .Lrow_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    mov     %rbp, %rsp
    pop     %rbp
    ret

    .size spmv, .-spmv
