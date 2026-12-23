# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes, for each row i and column j of B:
#   B[i][j] <- alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
#
# A: m x m unit lower triangular (row-major), B: m x n (row-major), in-place.
# Only the sub-diagonal entries of A (k > i) are read; other entries ignored.
#
# System V AMD64 args: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# Build: gcc -c trmm.S

    .text
    .globl trmm
    .type  trmm, @function

trmm:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Load arguments / set up constants
    mov    %rdi, %rbx            # %rbx = m
    mov    %rsi, %r12            # %r12 = n
    mov    %rdx, %r13            # %r13 = A
    mov    %rcx, %r14            # %r14 = &B[row i][0] (running row pointer)
    lea    (,%rdi,8), %r8        # %r8  = m*8   (byte stride of a row of A)
    lea    (,%rsi,8), %r9        # %r9  = n*8   (byte stride of a row of B)
    vmovapd %xmm0, %xmm5         # %xmm5 = alpha (scalar)
    vbroadcastsd %xmm0, %ymm1    # %ymm1 = alpha broadcast over 4 lanes

    xor    %ebp, %ebp            # i = 0

.Lrow_loop:
    cmp    %rbx, %rbp
    jae    .Ldone

    # %rsi = &A[i+1][i] = A + (i+1)*(m*8) + i*8
    mov    %rbp, %rdi
    inc    %rdi                  # i+1
    imul   %r8, %rdi             # (i+1)*m*8
    lea    (%r13,%rdi), %rsi     # A + (i+1)*(m*8)
    lea    (%rsi,%rbp,8), %rsi   # + i*8  -> &A[i+1][i]

    mov    %r14, %rcx            # %rcx = &B[i][0]
    xor    %r15d, %r15d          # j = 0

    # ---- vectorized column loop: process columns j..j+3 (4 doubles) ----
.Lcol_vec:
    mov    %r12, %rax
    sub    %r15, %rax            # remaining columns = n - j
    cmp    $4, %rax
    jb     .Lcol_scalar

    vmovupd (%rcx), %ymm2        # acc = B[i][j..j+3]

    # k-loop count = m - i - 1
    mov    %rbx, %r10
    sub    %rbp, %r10
    dec    %r10
    jz     .Lno_k_vec

    mov    %rsi, %r11            # %r11 = &A[k][i], k = i+1
    lea    (%rcx,%r9), %rax      # %rax = &B[k][j], k = i+1
.Lk_vec:
    vbroadcastsd (%r11), %ymm0   # A[k][i] into all 4 lanes
    vmulpd  (%rax), %ymm0, %ymm3 # A[k][i] * B[k][j..j+3]
    vaddpd  %ymm3, %ymm2, %ymm2  # acc += ...
    add    %r8, %r11             # next k: += m*8
    add    %r9, %rax             # next row of B
    dec    %r10
    jnz    .Lk_vec
.Lno_k_vec:
    vmulpd  %ymm1, %ymm2, %ymm2  # acc * alpha
    vmovupd %ymm2, (%rcx)        # store B[i][j..j+3]

    add    $32, %rcx             # advance 4 doubles
    add    $4, %r15              # j += 4
    jmp    .Lcol_vec

    # ---- scalar tail: one column at a time ----
.Lcol_scalar:
    cmp    %r12, %r15
    jae    .Lrow_end

    vmovsd  (%rcx), %xmm2        # acc = B[i][j]

    mov    %rbx, %r10
    sub    %rbp, %r10
    dec    %r10
    jz     .Lno_k_sca

    mov    %rsi, %r11            # %r11 = &A[k][i], k = i+1
    mov    %rcx, %rax
    add    %r9, %rax             # %rax = &B[k][j], k = i+1
.Lk_sca:
    vmovsd  (%r11), %xmm0        # A[k][i]
    vmulsd  (%rax), %xmm0, %xmm3 # A[k][i] * B[k][j]
    vaddsd  %xmm3, %xmm2, %xmm2  # acc += ...
    add    %r8, %r11
    add    %r9, %rax
    dec    %r10
    jnz    .Lk_sca
.Lno_k_sca:
    vmulsd  %xmm5, %xmm2, %xmm2  # acc * alpha
    vmovsd  %xmm2, (%rcx)        # store B[i][j]

    add    $8, %rcx
    inc    %r15                  # j += 1
    jmp    .Lcol_scalar

.Lrow_end:
    add    %r9, %r14             # advance to next row of B
    inc    %rbp                  # i += 1
    jmp    .Lrow_loop

.Ldone:
    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
