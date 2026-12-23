# trmm: B <- alpha * (B + U^T-style lower-unit-triangular product), in place
#
# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# For each row i (increasing), for each column j:
#   B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
# Rows k > i are not yet modified when row i is processed, so the
# computation is done in place. Columns are processed two at a time with
# SSE2 (packed double), with a scalar tail when n is odd.
# Only rbx, r12, r13, r14 are used besides the arguments; they are saved.

    .text
    .globl trmm
    .type  trmm, @function

trmm:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    unpcklpd %xmm0, %xmm0          # broadcast alpha into both lanes

    xor     %r10d, %r10d           # i = 0

.Li:
    cmp     %rdi, %r10             # i < m ?
    jge     .Ldone

    mov     %r10, %r11
    imul    %rsi, %r11             # i * n
    lea     (%rcx,%r11,8), %r11    # r11 = &B[i][0]

    xor     %r12d, %r12d           # j = 0

# ---- packed loop: two columns at a time ----
.Lj2:
    lea     2(%r12), %rax
    cmp     %rsi, %rax             # j + 2 <= n ?
    jg      .Lj1

    movupd  (%r11,%r12,8), %xmm1   # acc = B[i][j..j+1]

    lea     1(%r10), %r13          # k = i + 1
    mov     %r13, %rbx
    imul    %rdi, %rbx             # k * m
    add     %r10, %rbx             # k * m + i
    lea     (%rdx,%rbx,8), %rbx    # rbx = &A[k][i]

    mov     %r13, %r14
    imul    %rsi, %r14             # k * n
    add     %r12, %r14             # k * n + j
    lea     (%rcx,%r14,8), %r14    # r14 = &B[k][j]

.Lk2:
    cmp     %rdi, %r13             # k < m ?
    jge     .Lk2done
    movsd   (%rbx), %xmm2          # A[k][i]
    unpcklpd %xmm2, %xmm2          # broadcast
    movupd  (%r14), %xmm3          # B[k][j..j+1]
    mulpd   %xmm2, %xmm3
    addpd   %xmm3, %xmm1           # acc += A[k][i] * B[k][j..j+1]
    lea     (%rbx,%rdi,8), %rbx    # next row of A (stride m*8)
    lea     (%r14,%rsi,8), %r14    # next row of B (stride n*8)
    inc     %r13
    jmp     .Lk2

.Lk2done:
    mulpd   %xmm0, %xmm1           # * alpha
    movupd  %xmm1, (%r11,%r12,8)
    add     $2, %r12
    jmp     .Lj2

# ---- scalar tail: at most one column left ----
.Lj1:
    cmp     %rsi, %r12             # j < n ?
    jge     .Lrowdone

    movsd   (%r11,%r12,8), %xmm1   # acc = B[i][j]

    lea     1(%r10), %r13          # k = i + 1
    mov     %r13, %rbx
    imul    %rdi, %rbx
    add     %r10, %rbx
    lea     (%rdx,%rbx,8), %rbx    # &A[k][i]

    mov     %r13, %r14
    imul    %rsi, %r14
    add     %r12, %r14
    lea     (%rcx,%r14,8), %r14    # &B[k][j]

.Lk1:
    cmp     %rdi, %r13
    jge     .Lk1done
    movsd   (%rbx), %xmm2          # A[k][i]
    movsd   (%r14), %xmm3          # B[k][j]
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1
    lea     (%rbx,%rdi,8), %rbx
    lea     (%r14,%rsi,8), %r14
    inc     %r13
    jmp     .Lk1

.Lk1done:
    mulsd   %xmm0, %xmm1           # * alpha
    movsd   %xmm1, (%r11,%r12,8)

.Lrowdone:
    inc     %r10
    jmp     .Li

.Ldone:
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size  trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
