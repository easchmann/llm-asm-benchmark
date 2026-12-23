    .text
    .globl mvt
    .type mvt, @function

/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * Computes:
 *   x1 = x1 + A * y_1
 *   x2 = x2 + A^T * y_2
 *
 * Uses AVX2 for 4 doubles at a time where possible.
 * Falls back to scalar for remainder and small n.
 */

mvt:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp               /* align stack to 16 bytes */

    /* Save arguments */
    mov     %rdi, %r10             /* n */
    mov     %rsi, %r11             /* x1 */
    mov     %rdx, %r12             /* x2 */
    mov     %rcx, %r13             /* y_1 */
    mov     %r8,  %r14             /* y_2 */
    mov     %r9,  %r15             /* A */

    /* Handle small n or remainder separately */
    cmp     $4, %r10
    jl      .Lscalar_all

    /* Main AVX2 path: process blocks of 4 rows/columns */
    mov     %r10, %rax
    xor     %edx, %edx
    mov     $4, %ecx
    div     %rcx                   /* rax = n/4, rdx = n%4 */
    mov     %rax, %r8              /* number of 4-element blocks */
    mov     %rdx, %r9              /* remainder (0-3) */

    xor     %ebx, %ebx             /* block index = 0 */
.Lblock_loop:
    /* x1 block: for rows i = 4*block .. 4*block+3 */
    lea     (%r13,%rbx,8), %rax    /* y_1 + block*4 (each element 8 bytes) */
    vmovupd (%rax), %ymm0          /* y_1[4*block .. 4*block+3] */

    lea     (%r11,%rbx,8), %rcx    /* x1 + block*4 */
    lea     (%r15,%rbx,8), %rax    /* A + block*4 (each row has 4 elements) */
    mov     $4, %rsi               /* row counter */
.Lrow_loop:
    vmovupd (%rax), %ymm1          /* A[row][4*block .. 4*block+3] */
    vmulpd  %ymm0, %ymm1, %ymm2
    vmovupd (%rcx), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm3
    vmovupd %ymm3, (%rcx)
    add     $32, %rax              /* next row: 4 doubles = 32 bytes */
    add     $32, %rcx              /* next x1 element (4 doubles) */
    dec     %rsi
    jnz     .Lrow_loop

    /* x2 block: for columns j = 4*block .. 4*block+3 */
    lea     (%r14,%rbx,8), %rax    /* y_2 + block*4 */
    vmovupd (%rax), %ymm0          /* y_2[4*block .. 4*block+3] */

    lea     (%r12,%rbx,8), %rcx    /* x2 + block*4 */
    lea     (%r15,%rbx,8), %rax    /* A + column offset (start at row 0) */
    mov     $4, %rsi               /* column counter */
.Lcol_loop:
    /* Gather A[0][col], A[1][col], A[2][col], A[3][col] */
    vmovsd  (%rax), %xmm4
    vmovsd  (%rax,%r10,8), %xmm5
    vmovsd  (%rax,%r10,16), %xmm6
    vmovsd  (%rax,%r10,24), %xmm7
    vinsertf128 $1, %xmm6, %ymm4, %ymm4
    vinsertf128 $1, %xmm7, %ymm5, %ymm5
    vshufpd  $0, %ymm5, %ymm4, %ymm1

    vmulpd  %ymm0, %ymm1, %ymm2
    vmovupd (%rcx), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm3
    vmovupd %ymm3, (%rcx)

    add     $8, %rax               /* next column (one double) */
    add     $32, %rcx              /* next x2 element (4 doubles) */
    dec     %rsi
    jnz     .Lcol_loop

    inc     %rbx
    cmp     %r8, %rbx
    jl      .Lblock_loop

    /* Handle remainder (if any) */
    test    %r9, %r9
    jz      .Ldone
    mov     %r9, %r10              /* set n to remainder */
    /* fall through to scalar on last rows/cols only */

.Lscalar_all:
    /* Scalar path: straightforward double loop for all n (or remainder) */
    xor     %ebx, %ebx             /* i = 0 */
.Lscalar_i:
    /* x1[i] = sum_j A[i*n+j] * y_1[j] */
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %r9d, %r9d             /* j = 0 */
.Lscalar_j1:
    mov     %r15, %rax
    mov     %rbx, %rcx
    imul    %r10, %rcx             /* i*n */
    lea     (%rax,%rcx,8), %rax
    lea     (%rax,%r9,8), %rax     /* A[i*n+j] */
    vmovsd  (%rax), %xmm1
    lea     (%r13,%r9,8), %rdx
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    inc     %r9
    cmp     %r10, %r9
    jl      .Lscalar_j1

    lea     (%r11,%rbx,8), %rax
    vmovsd  (%rax), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)

    /* x2[i] = sum_j A[j*n+i] * y_2[j] */
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %r9d, %r9d             /* j = 0 */
.Lscalar_j2:
    mov     %r15, %rax
    mov     %r9, %rcx
    imul    %r10, %rcx             /* j*n */
    add     %rbx, %rcx             /* j*n + i */
    lea     (%rax,%rcx,8), %rax
    vmovsd  (%rax), %xmm1
    lea     (%r14,%r9,8), %rdx
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    inc     %r9
    cmp     %r10, %r9
    jl      .Lscalar_j2

    lea     (%r12,%rbx,8), %rax
    vmovsd  (%rax), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)

    inc     %rbx
    cmp     %r10, %rbx
    jl      .Lscalar_i

.Ldone:
    vzeroupper
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size mvt, .-mvt
