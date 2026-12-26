# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes, for each row i and column j of B:
#   B[i][j] <- alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
#
# A: m x m unit lower triangular (row-major), B: m x n (row-major), in-place.
#
# System V AMD64 args: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# Build: gcc -c trmm.S

    .text
    .globl trmm
    .type  trmm, @function

trmm:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    # Load arguments / set up constants
    mov    rbx, rdi              # rbx = m
    mov    r12, rsi              # r12 = n
    mov    r13, rdx              # r13 = A
    mov    r14, rcx              # r14 = &B[row i][0] (running row pointer)
    lea    r8,  [rdi*8]          # r8  = m*8   (byte stride of a row of A)
    lea    r9,  [rsi*8]          # r9  = n*8   (byte stride of a row of B)
    vmovapd xmm5, xmm0           # xmm5 = alpha (scalar)
    vbroadcastsd ymm1, xmm0      # ymm1 = alpha broadcast over 4 lanes

    xor    ebp, ebp              # i = 0

.Lrow_loop:
    cmp    rbp, rbx
    jae    .Ldone

    # rsi = &A[i+1][i] = A + (i+1)*(m*8) + i*8
    mov    rdi, rbp
    inc    rdi                   # i+1
    imul   rdi, r8               # (i+1)*m*8
    lea    rsi, [r13 + rdi]      # A + (i+1)*(m*8)
    lea    rsi, [rsi + rbp*8]    # + i*8  -> &A[i+1][i]

    mov    rcx, r14              # rcx = &B[i][0]
    xor    r15d, r15d            # j = 0

    # ---- vectorized column loop: process columns j..j+3 (4 doubles) ----
.Lcol_vec:
    mov    rax, r12
    sub    rax, r15              # remaining columns = n - j
    cmp    rax, 4
    jb     .Lcol_scalar

    vmovupd ymm2, [rcx]          # acc = B[i][j..j+3]

    # k-loop count = m - i - 1
    mov    r10, rbx
    sub    r10, rbp
    dec    r10
    jz     .Lno_k_vec

    mov    r11, rsi              # r11 = &A[k][i], k = i+1
    lea    rax, [rcx + r9]       # rax = &B[k][j], k = i+1
.Lk_vec:
    vbroadcastsd ymm0, [r11]     # A[k][i] into all 4 lanes
    vmulpd  ymm3, ymm0, [rax]    # A[k][i] * B[k][j..j+3]
    vaddpd  ymm2, ymm2, ymm3     # acc += ...
    add    r11, r8               # next k: += m*8
    add    rax, r9               # next row of B
    dec    r10
    jnz    .Lk_vec
.Lno_k_vec:
    vmulpd  ymm2, ymm2, ymm1     # acc * alpha
    vmovupd [rcx], ymm2          # store B[i][j..j+3]

    add    rcx, 32               # advance 4 doubles
    add    r15, 4                # j += 4
    jmp    .Lcol_vec

    # ---- scalar tail: one column at a time ----
.Lcol_scalar:
    cmp    r15, r12
    jae    .Lrow_end

    vmovsd  xmm2, [rcx]          # acc = B[i][j]

    mov    r10, rbx
    sub    r10, rbp
    dec    r10
    jz     .Lno_k_sca

    mov    r11, rsi              # r11 = &A[k][i], k = i+1
    mov    rax, rcx
    add    rax, r9               # rax = &B[k][j], k = i+1
.Lk_sca:
    vmovsd  xmm0, [r11]          # A[k][i]
    vmulsd  xmm3, xmm0, [rax]    # A[k][i] * B[k][j]
    vaddsd  xmm2, xmm2, xmm3     # acc += ...
    add    r11, r8
    add    rax, r9
    dec    r10
    jnz    .Lk_sca
.Lno_k_sca:
    vmulsd  xmm2, xmm2, xmm5     # acc * alpha
    vmovsd  [rcx], xmm2          # store B[i][j]

    add    rcx, 8
    inc    r15                   # j += 1
    jmp    .Lcol_scalar

.Lrow_end:
    add    r14, r9               # advance to next row of B
    inc    rbp                   # i += 1
    jmp    .Lrow_loop

.Ldone:
    vzeroupper
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbp
    pop    rbx
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
