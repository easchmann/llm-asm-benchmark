.globl mvt
.text

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
# System V: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A

mvt:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx          # n
    movq %rsi, %r12          # x1
    movq %rdx, %r13          # x2
    movq %rcx, %r14          # y_1
    movq %r8, %r15           # y_2
    movq %r9, %rbp           # A

    # -------------------------------------------------
    # Part 1: x1 += A * y_1
    # -------------------------------------------------
    xorq %rdi, %rdi          # i = 0
.L1_outer:
    cmpq %rbx, %rdi
    jge .L1_done

    movq %rdi, %rax
    imulq %rbx, %rax
    leaq (%rbp,%rax,8), %r10   # &A[i*n]

    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rsi, %rsi            # j = 0

    movq %rbx, %rcx
    andq $-4, %rcx             # n4 = n & ~3

.L1_vector:
    cmpq %rcx, %rsi
    jge .L1_scalar_start

    vmovupd (%r10,%rsi,8), %ymm1
    vmovupd (%r14,%rsi,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    addq $4, %rsi
    jmp .L1_vector

.L1_scalar_start:
    cmpq %rbx, %rsi
    jge .L1_reduce

.L1_scalar:
    movsd (%r10,%rsi,8), %xmm1
    movsd (%r14,%rsi,8), %xmm2
    mulsd %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rsi
    cmpq %rbx, %rsi
    jl .L1_scalar

.L1_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    movsd (%r12,%rdi,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    movsd %xmm0, (%r12,%rdi,8)

    incq %rdi
    jmp .L1_outer

.L1_done:
    # -------------------------------------------------
    # Part 2: x2 += A^T * y_2
    # This loop iterates over columns j of A, and for each
    # column computes the dot product with y_2 over all rows.
    # For clarity and correctness, we use a scalar inner loop.
    # -------------------------------------------------
    xorq %rdi, %rdi          # j (column of A)
.L2_outer:
    cmpq %rbx, %rdi
    jge .L2_done

    vxorpd %xmm0, %xmm0, %xmm0   # scalar accumulator (in low quad)
    xorq %rsi, %rsi              # i (row of A)

.L2_scalar:
    cmpq %rbx, %rsi
    jge .L2_finish

    # address of A[i*n + j]
    movq %rsi, %rax
    imulq %rbx, %rax
    addq %rdi, %rax
    leaq (%rbp,%rax,8), %r10

    movsd (%r10), %xmm1
    movsd (%r15,%rsi,8), %xmm2
    mulsd %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rsi
    jmp .L2_scalar

.L2_finish:
    movsd (%r13,%rdi,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    movsd %xmm0, (%r13,%rdi,8)

    incq %rdi
    jmp .L2_outer

.L2_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
