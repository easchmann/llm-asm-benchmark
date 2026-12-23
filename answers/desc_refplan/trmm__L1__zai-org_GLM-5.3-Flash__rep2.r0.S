# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes, for each row i in increasing order and each column j:
#   B[i][j] <- alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
# A is unit lower triangular (only k > i entries read), row-major.
#
# GNU assembler (AT&T syntax), x86-64 System V, AVX (256-bit).

    .text
    .globl trmm
    .p2align 4
trmm:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    mov    %rdi, %r13
    shl    $3, %r13              # r13 = 8*m      (stride between rows of A)
    mov    %rsi, %r14
    shl    $3, %r14              # r14 = 8*n      (stride between rows of B)
    lea    8(%r13), %r15         # r15 = 8*(m+1)  (advance of A[k][i] per row i)

    vbroadcastss %xmm0, %ymm0    # ymm0 = alpha broadcast (low lane = alpha too)

    xor    %r9d, %r9d            # r9 = i (row index)
    mov    %rcx, %r8             # r8 = pointer to row i of B
    lea    (%rdx,%r13), %rax     # rax = &A[1][0] = A + 8*(i*(m+1) + m) at i = 0

.Lrow_loop:
    lea    1(%r9), %r11          # r11 = k, starts at i+1
    lea    (%r8,%r14), %r10      # r10 = pointer to row k of B (starts at row i+1)

.Lk_loop:
    cmp    %rdi, %r11            # k < m ?
    jge    .Lk_done
    vmovss (%rax), %xmm2         # A[k][i]
    vbroadcastss %xmm2, %ymm2    # ymm2 = A[k][i] broadcast (low lane kept)
    xor    %ebx, %ebx            # rbx = j

.Lj_vec:
    cmp    %r12, %rbx
    jge    .Lj_tail
    vmovupd (%r8,%rbx,8), %ymm3  # B[i][j..j+3]
    vmovupd (%r10,%rbx,8), %ymm4 # B[k][j..j+3]
    vmulpd %ymm2, %ymm4, %ymm4   # A[k][i] * B[k][..]
    vaddpd %ymm4, %ymm3, %ymm3   # += into B[i][..]
    vmovupd %ymm3, (%r8,%rbx,8)
    add    $4, %rbx
    jmp    .Lj_vec

.Lj_tail:
    cmp    %rsi, %rbx            # scalar tail, j < n
    jge    .Lk_next
    vmovsd (%r8,%rbx,8), %xmm3   # B[i][j]
    vmovsd (%r10,%rbx,8), %xmm4  # B[k][j]
    vmulsd %xmm2, %xmm4, %xmm4   # A[k][i] * B[k][j]
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%rbx,8)
    inc    %rbx
    jmp    .Lj_tail

.Lk_next:
    add    %r15, %rax            # next A[k][i]: + 8*m
    add    %r14, %r10            # next row k of B
    inc    %r11
    jmp    .Lk_loop

.Lk_done:
    # scale row i by alpha
    xor    %ebx, %ebx

.Ls_vec:
    cmp    %r12, %rbx
    jge    .Ls_tail
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    add    $4, %rbx
    jmp    .Ls_vec

.Ls_tail:
    cmp    %rsi, %rbx            # scalar tail, j < n
    jge    .Lrow_next
    vmovsd (%r8,%rbx,8), %xmm3   # B[i][j] (low lane of ymm0 is alpha)
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%rbx,8)
    inc    %rbx
    jmp    .Ls_tail

.Lrow_next:
    add    %r14, %r8             # next row i of B
    add    %r15, %rax            # A pointer: +(m+1) elements for next i
    inc    %r9
    cmp    %rdi, %r9             # i < m ?
    jl     .Lrow_loop

    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    vzeroupper
    ret

    .section .note.GNU-stack,"",@progbits
