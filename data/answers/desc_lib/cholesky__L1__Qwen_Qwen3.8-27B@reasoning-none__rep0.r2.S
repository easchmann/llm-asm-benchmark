# x86-64 Linux, System V ABI
# long cholesky(long n, double *A)

    .text
    .globl cholesky
    .type cholesky, @function

cholesky:
    pushq   %rbp
    pushq   %rbx
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14        # r14 = n
    movq    %rsi, %r15        # r15 = A
    xorps   %xmm5, %xmm5      # xmm5 = 0.0
    xorq    %r12, %r12        # r12 = j

.Louter:
    cmpq    %r14, %r12
    jge     .Lret0

    # Compute row offset for row j: j * n * 8
    # Save in rbx = j * n * 8
    movq    %r14, %rax
    imulq   %r12, %rax
    leaq    0(,%rax,8), %rbx  # rbx = j * n * 8

    # Load A[j][j] at A + j*n*8 + j*8
    leaq    0(,%r12,8), %rax
    addq    %rbx, %rax
    addq    %r15, %rax
    movsd   (%rax), %xmm0     # xmm0 = A[j][j]

    # Compute sum = sum_{k=0}^{j-1} A[j][k]^2
    movsd   %xmm5, %xmm1      # xmm1 = 0.0 (sum)
    xorq    %r11, %r11        # r11 = k

.Lsj:
    cmpq    %r12, %r11
    jge     .Ld
    # A[j][k] is at A + j*n*8 + k*8
    leaq    0(,%r11,8), %rax
    addq    %rbx, %rax
    addq    %r15, %rax
    movsd   (%rax), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    incq    %r11
    jmp     .Lsj

.Ld:
    subsd   %xmm1, %xmm0      # d = A[j][j] - sum

    # Check if d > 0 (strictly greater than 0)
    ucomisd %xmm5, %xmm0
    ja      .Lsq              # if d > 0, continue
    # d <= 0: return j + 1
    leaq    1(%r12), %rax
    jmp     .Lepilogue

.Lsq:
    sqrtsd  %xmm0, %xmm0
    # Store A[j][j] = sqrt(d)
    leaq    0(,%r12,8), %rax
    addq    %rbx, %rax
    addq    %r15, %rax
    movsd   %xmm0, (%rax)
    movsd   %xmm0, %xmm3      # xmm3 = sqrt(d)

    # For each row i from j+1 to n-1
    leaq    1(%r12), %r13     # r13 = i

.Linner_i:
    cmpq    %r14, %r13
    jge     .Lnext_j

    # Compute row offset for row i: i * n * 8
    # Save in rax = i * n * 8
    movq    %r14, %rax
    imulq   %r13, %rax
    leaq    0(,%rax,8), %rax  # rax = i * n * 8

    # Load A[i][j] at A + i*n*8 + j*8
    leaq    0(,%r12,8), %r10
    addq    %rax, %r10
    addq    %r15, %r10
    movsd   (%r10), %xmm4     # xmm4 = A[i][j]

    # Compute sum = sum_{k=0}^{j-1} A[i][k] * A[j][k]
    movsd   %xmm5, %xmm1      # xmm1 = 0.0 (sum)
    xorq    %r11, %r11        # r11 = k

.Lik:
    cmpq    %r12, %r11
    jge     .Lupd
    # A[i][k] is at A + i*n*8 + k*8
    leaq    0(,%r11,8), %r10
    addq    %rax, %r10
    addq    %r15, %r10
    movsd   (%r10), %xmm2     # xmm2 = A[i][k]

    # A[j][k] is at A + j*n*8 + k*8
    leaq    0(,%r11,8), %r10
    addq    %rbx, %r10
    addq    %r15, %r10
    movsd   (%r10), %xmm6     # xmm6 = A[j][k]

    mulsd   %xmm6, %xmm2      # xmm2 = A[i][k] * A[j][k]
    addsd   %xmm2, %xmm1
    incq    %r11
    jmp     .Lik

.Lupd:
    # A[i][j] = (A[i][j] - sum) / A[j][j]
    subsd   %xmm1, %xmm4      # xmm4 = A[i][j] - sum
    divsd   %xmm3, %xmm4      # xmm4 = (A[i][j] - sum) / A[j][j]

    # Store A[i][j]
    movsd   %xmm4, (%r10)

    incq    %r13
    jmp     .Linner_i

.Lnext_j:
    incq    %r12
    jmp     .Louter

.Lret0:
    xorq    %rax, %rax        # return 0

.Lepilogue:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %rbx
    popq    %rbp
    ret

    .size cholesky, . - cholesky
