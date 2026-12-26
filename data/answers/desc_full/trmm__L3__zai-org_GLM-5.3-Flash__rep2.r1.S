/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * B := alpha * A^T * B
 * where A is an m x m unit lower triangular matrix (row-major; only the
 * strictly lower-triangular entries A[k][i] with k > i are read) and
 * B is an m x n row-major matrix, overwritten in place.
 *
 * For each row i:  B[i][j] = alpha * ( B[i][j] + sum_{k>i} A[k][i]*B[k][j] )
 * (the k == i term comes from the unit diagonal).
 *
 * Rows i are processed in increasing order, so when row i reads rows k > i
 * those rows still hold their original values (in-place is safe).
 *
 * GNU assembler, AT&T syntax, x86-64 System V.  Uses SSE2 only.
 *
 * Register map:
 *   r12 = m, r13 = n, r14 = A base, r15 = B base
 *   rbp = A row stride (m*8), rbx = B row stride (n*8)
 *   r9  = i, r10 = k iteration count, r11 = &A[i+1][i]
 */

    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12              # m
    mov     %rsi, %r13              # n
    mov     %rcx, %r14              # A   (4th integer arg is in %rcx)
    mov     %r8, %r15               # B   (5th integer arg is in %r8)
    unpcklpd %xmm0, %xmm0           # xmm0 = {alpha, alpha}

    mov     %r12, %rax
    shl     $3, %rax
    mov     %rax, %rbp              # A row stride in bytes
    mov     %r13, %rax
    shl     $3, %rax
    mov     %rax, %rbx              # B row stride in bytes

    xor     %r9, %r9                # i = 0

/* ------------------------------------------------------------------ */
/* Main row loop                                                       */
/* ------------------------------------------------------------------ */
.Li_loop:
    # r11 = &A[i+1][i] = A + (i*m + i)*8 + m*8
    mov     %r12, %rax
    imul    %r9, %rax
    add     %r9, %rax
    shl     $3, %rax
    add     %r14, %rax
    add     %rbp, %rax
    mov     %rax, %r11

    # r10 = m - i - 1  (number of k iterations; may be 0)
    mov     %r12, %r10
    sub     %r9, %r10
    dec     %r10

    # rsi = &B[i][0]
    mov     %r9, %rax
    imul    %rbx, %rax
    lea     (%r15,%rax,1), %rsi

    # rcx = number of 2-column chunks = n/2
    mov     %r13, %rcx
    shr     $1, %rcx

/* ------------------------------------------------------------------ */
/* Vectorized part: two doubles per iteration                          */
/* ------------------------------------------------------------------ */
.Lj_loop:
    movupd  (%rsi), %xmm2           # acc = B[i][j..j+1] (unit diagonal term)
    mov     %r11, %rdi              # rdi = &A[i+1][i]
    lea     (%rsi,%rbx,1), %rdx     # rdx = &B[i+1][j]
    mov     %r10, %r8               # k counter (dec skips loop if zero)
.Lk_loop:
    movsd   (%rdi), %xmm1           # a = A[k][i]
    unpcklpd %xmm1, %xmm1           # broadcast
    movupd  (%rdx), %xmm3           # B[k][j..j+1]
    mulpd   %xmm1, %xmm3
    addpd   %xmm3, %xmm2
    add     %rbp, %rdi
    add     %rbx, %rdx
    dec     %r8
    jnz     .Lk_loop
    mulpd   %xmm0, %xmm2            # scale by alpha
    movupd  %xmm2, (%rsi)
    add     $16, %rsi               # next 2-column chunk
    dec     %rcx
    jnz     .Lj_loop

/* ------------------------------------------------------------------ */
/* Scalar tail: last column when n is odd                              */
/* ------------------------------------------------------------------ */
    test    $1, %r13
    jz      .Lnext_i
    mov     %r9, %rax
    imul    %rbx, %rax
    lea     (%r15,%rax,1), %rsi
    lea     -8(%rsi,%rbx,1), %rsi   # &B[i][n-1]
    movsd   (%rsi), %xmm2           # acc = B[i][n-1]
    mov     %r11, %rdi              # rdi = &A[i+1][i]
    lea     (%rsi,%rbx,1), %rdx     # rdx = &B[i+1][n-1]
    mov     %r10, %r8
.Lsk_loop:
    movsd   (%rdi), %xmm1           # a = A[k][i]
    movsd   (%rdx), %xmm3           # B[k][n-1]
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    add     %rbp, %rdi
    add     %rbx, %rdx
    dec     %r8
    jnz     .Lsk_loop
    mulsd   %xmm0, %xmm2            # scale by alpha
    movsd   %xmm2, (%rsi)

.Lnext_i:
    inc     %r9
    cmp     %r12, %r9
    jb      .Li_loop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   trmm, .-trmm
