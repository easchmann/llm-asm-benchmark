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
 */

    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12              # m
    mov     %rsi, %r15              # n
    mov     %rdx, %r11              # A
    mov     %rdi, %rbx
    shl     $3, %rbx                # m*8 : row stride of A in bytes
    mov     %rsi, %r13
    shl     $3, %r13                # n*8 : row stride of B in bytes
    add     %rbx, %r11              # &A[1][0]  (start of A column entries for i=0)
    unpcklpd %xmm0, %xmm0           # xmm0 = {alpha, alpha}
    mov     %r15, %r14
    shr     $1, %r14                # number of full column pairs (n/2)
    xor     %r9, %r9                # i = 0

/* ------------------------------------------------------------------ */
/* Vectorized part: columns 0 .. 2*(n/2)-1, two doubles at a time      */
/* ------------------------------------------------------------------ */
.Li_loop:
    # rsi = &B[i][0]
    mov     %r9, %rax
    imul    %r13, %rax              # i * n * 8
    lea     (%rcx,%rax,1), %rsi
    mov     %r14, %r10              # pair counter for this row

.Lj_loop:
    # end pointer for this chunk: rsi + (m - i) * r13
    # (B[k][j] = rsi + (k-i)*r13; stop when k reaches m)
    mov     %r12, %rax
    sub     %r9, %rax               # m - i
    imul    %r13, %rax
    add     %rsi, %rax              # rax = end (exclusive)
    lea     (%rsi,%r13,1), %rdx     # rdx = &B[i+1][j]
    mov     %r11, %rdi              # rdi = &A[i+1][i]
    movupd  (%rsi), %xmm2           # accumulator from B[i][j], B[i][j+1]

.Lk_loop:
    movsd   (%rdi), %xmm1           # a = A[k][i]
    unpcklpd %xmm1, %xmm1           # duplicate into both lanes
    movupd  (%rdx), %xmm4           # B[k][j], B[k][j+1]
    mulpd   %xmm1, %xmm4
    addpd   %xmm4, %xmm2
    add     %rbx, %rdi              # next row of A
    add     %r13, %rdx              # next row of B
    cmp     %rax, %rdx
    jb      .Lk_loop

    mulpd   %xmm0, %xmm2            # scale by alpha
    movupd  %xmm2, (%rsi)
    add     $16, %rsi               # next 2-column chunk
    dec     %r10
    jnz     .Lj_loop

    # advance per-i pointers
    add     %rbx, %r11
    add     $8, %r11                # &A[i+2][i+1] will be next start
    inc     %r9
    cmp     %r12, %r9
    jb      .Li_loop

/* ------------------------------------------------------------------ */
/* Scalar part: remaining column n-1 (only when n is odd)              */
/* ------------------------------------------------------------------ */
    mov     %r15, %rax
    test    $1, %rax
    jz      .Ldone
    xor     %r9, %r9                # i = 0

.Lti_loop:
    mov     %r9, %rax
    imul    %r13, %rax              # i * n * 8
    add     %rcx, %rax
    lea     -8(%rax,%r15,8), %rsi   # rsi = &B[i][n-1]
    mov     %r12, %rax
    sub     %r9, %rax               # m - i
    imul    %r13, %rax
    add     %rsi, %rax              # rax = end pointer (exclusive)
    lea     (%rsi,%r13,1), %rdx     # rdx = &B[i+1][n-1]
    mov     %r9, %rdi
    imul    %rbx, %rdi              # i * m * 8
    lea     (%rdi,%r9,8), %rdi      # + i*8
    add     %rbx, %rdi              # rdi = &A[i+1][i]
    movsd   (%rsi), %xmm2

.Ltk_loop:
    movsd   (%rdi), %xmm1           # a = A[k][i]
    movsd   (%rdx), %xmm3           # B[k][n-1]
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    add     %rbx, %rdi
    add     %r13, %rdx
    cmp     %rax, %rdx
    jb      .Ltk_loop

    mulsd   %xmm0, %xmm2            # scale by alpha
    movsd   %xmm2, (%rsi)
    inc     %r9
    cmp     %r12, %r9
    jb      .Lti_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   trmm, .-trmm
