# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes, for each row i in increasing order and each column j:
#   B[i][j] <- alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
# A is unit lower triangular (only entries with k > i are read), row-major.
#
# GNU assembler (AT&T syntax), x86-64 System V, AVX/AVX2 (256-bit).
#
# Fixes vs. previous version:
#  - The A[k][i] pointer is now recomputed at the start of every row loop
#    iteration.  The old scheme (advance 8*m per k, 8*(m+1) per i) drifted
#    out of bounds: it is not a valid closed form for &A[i+1][i], which is
#    what caused the SIGSEGV.
#  - vmovss/vbroadcastss (32-bit) are replaced with 64-bit double handling:
#    vbroadcastsd is used for both A[k][i] and alpha.  Broadcasting only the
#    low 32 bits of a double corrupts its value.
#  - Fixed the .note.GNU-stack section directive typo (@progbits).

    .text
    .globl trmm
    .p2align 4
trmm:
    push %rbx
    push %r12
    push %r13
    push %r14

    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    mov    %rsi, %r14
    shl    $3, %r14              # r14 = 8*n      (stride between rows of B)
    mov    %rsi, %r12
    and    $-4, %r12             # r12 = n & -4   (vector loop bound)

    mov    %rdi, %r13
    shl    $3, %r13              # r13 = 8*m      (A row stride, per-k advance)

    vbroadcastsd %xmm0, %ymm0    # ymm0 = alpha in all lanes (xmm0 low = alpha)

    xor    %r9d, %r9d            # r9 = i (row index)
    mov    %rcx, %r8             # r8 = pointer to row i of B

.Lrow_loop:
    # rax = &A[i+1][i] = A + 8*((i+1)*m + i) = A + 8*m*(i+1) + 8*i
    mov    %r9, %rax
    imul   %r13, %rax            # 8*m*i
    add    %rdx, %rax            # A + 8*m*i
    add    %r13, %rax            # A + 8*m*(i+1)
    lea    (%rax,%r9,8), %rax    # A + 8*m*(i+1) + 8*i

    lea    1(%r9), %r11          # r11 = k, starts at i+1
    lea    (%r8,%r14), %r10      # r10 = pointer to row k of B

.Lk_loop:
    cmp    %rdi, %r11            # k < m ?
    jge    .Lk_done
    vbroadcastsd (%rax), %ymm2   # ymm2 = A[k][i] in all lanes (low lane kept)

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
    add    %r13, %rax            # next A[k][i]: + 8*m (one A row down, same column)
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
    vmovsd (%r8,%rbx,8), %xmm3   # B[i][j] (xmm0 low lane holds alpha)
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%rbx,8)
    inc    %rbx
    jmp    .Ls_tail

.Lrow_next:
    add    %r14, %r8             # next row i of B
    inc    %r9
    cmp    %rdi, %r9             # i < m ?
    jl     .Lrow_loop

    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    vzeroupper
    ret

    .section .note.GNU-stack,"",@progbits
