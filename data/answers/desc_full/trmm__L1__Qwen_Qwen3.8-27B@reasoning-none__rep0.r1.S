.text
.globl trmm
.type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# System V x86-64 calling convention:
#   m     -> %rdi
#   n     -> %rsi
#   alpha -> %xmm0
#   A     -> %rdx
#   B     -> %rcx

trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # Save arguments to callee-saved registers
    movq    %rdi, %r12      # r12 = m
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B

    # alpha is in xmm0, save it in xmm4 (callee-saved)
    movsd   %xmm0, %xmm4

    # Check if m == 0 or n == 0, return immediately
    testq   %r12, %r12
    jz      .Ldone
    testq   %r13, %r13
    jz      .Ldone

    # Outer loop: i from 0 to m-1
    xorq    %rbx, %rbx      # rbx = i = 0

.Louter_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    # Middle loop: j from 0 to n-1
    xorq    %rax, %rax      # rax = j = 0

.Lmid_loop:
    cmpq    %r13, %rax
    jge     .Lnext_i

    # Compute sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
    xorps   %xmm1, %xmm1    # xmm1 = 0.0 (sum)

    # k from i+1 to m-1
    movq    %rbx, %rcx
    addq    $1, %rcx        # rcx = k = i+1

    # If k >= m, skip inner loop
    cmpq    %r12, %rcx
    jge     .Lcompute

.Linner_loop:
    cmpq    %r12, %rcx
    jge     .Lcompute

    # A[k][i] at A + (k*m + i)*8
    # B[k][j] at B + (k*n + j)*8

    # Compute address of A[k][i]: r14 + (rcx * r12 + rbx) * 8
    movq    %rcx, %rdi
    imulq   %r12, %rdi      # rdi = k * m
    addq    %rbx, %rdi      # rdi = k*m + i
    leaq    (%r14, %rdi, 8), %rdi   # rdi = &A[k][i]

    # Compute address of B[k][j]: r15 + (rcx * r13 + rax) * 8
    movq    %rcx, %rsi
    imulq   %r13, %rsi      # rsi = k * n
    addq    %rax, %rsi      # rsi = k*n + j
    leaq    (%r15, %rsi, 8), %rsi   # rsi = &B[k][j]

    # Load and multiply
    movsd   (%rdi), %xmm2    # xmm2 = A[k][i]
    movsd   (%rsi), %xmm3    # xmm3 = B[k][j]
    mulsd   %xmm2, %xmm3     # xmm3 = A[k][i] * B[k][j]
    addsd   %xmm3, %xmm1     # xmm1 += A[k][i] * B[k][j]

    addq    $1, %rcx
    jmp     .Linner_loop

.Lcompute:
    # B[i][j] = alpha * (B[i][j] + sum)
    # Address of B[i][j]: r15 + (rbx * r13 + rax) * 8
    movq    %rbx, %rdi
    imulq   %r13, %rdi      # rdi = i * n
    addq    %rax, %rdi      # rdi = i*n + j
    leaq    (%r15, %rdi, 8), %rdi   # rdi = &B[i][j]

    movsd   (%rdi), %xmm2    # xmm2 = B[i][j]
    addsd   %xmm1, %xmm2     # xmm2 = B[i][j] + sum
    mulsd   %xmm4, %xmm2     # xmm2 = alpha * (B[i][j] + sum)
    movsd   %xmm2, (%rdi)    # Store back

    addq    $1, %rax
    jmp     .Lmid_loop

.Lnext_i:
    addq    $1, %rbx
    jmp     .Louter_loop

.Ldone:
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.size trmm, .-trmm
