    .text
    .globl trmm

# void trmm(long m, long n, double alpha, const double *A, double *B)
# A: unit lower triangular, row-major, m x m (uses only below diagonal)
# B: input/output, row-major, m x n
# Computes: B = alpha * A^T * B

trmm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    subq $8, %rsp

    movq %rdi, %r12         # m
    movq %rsi, %r13         # n
    movsd %xmm0, %xmm3      # alpha
    movq %rcx, %r14         # A
    movq %r8, %r15          # B

    # For each row i of B
    xorq %rbx, %rbx         # i = 0
.Lrow_loop:
    cmpq %r12, %rbx
    jge .Ldone

    # B_row_i = B + i*n
    movq %r13, %rax
    imulq %rbx, %rax
    leaq (%r15,%rax,8), %r9 # r9 = row i pointer

    # Start j = i+1
    leaq 1(%rbx), %rcx
    cmpq %r12, %rcx
    jge .Lnext_i

    # Precompute A[j][i] pointer for j = i+1
    movq %r12, %rax
    imulq %rcx, %rax
    addq %rbx, %rax
    leaq (%r14,%rax,8), %r10  # r10 = &A[i+1][i]

.Lj_loop:
    # Load scalar A[j][i]
    movsd (%r10), %xmm0
    mulsd %xmm3, %xmm0        # alpha * A[j][i]

    # Vector path: process 4 doubles at a time
    movq %r13, %rax
    shrq $2, %rax             # n/4
    testq %rax, %rax
    je .Lscalar_path

    # Set pointers
    movq %r9, %rdi            # dest = row i
    # B_j = B + j*n
    movq %r13, %rax
    imulq %rcx, %rax
    leaq (%r15,%rax,8), %rsi  # src = row j

    vbroadcastsd %xmm0, %ymm0 # broadcast scalar

    movq %r13, %rbp
    shrq $2, %rbp             # count4

.Lvec_loop:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vfmadd231pd %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%rdi)
    addq $32, %rsi
    addq $32, %rdi
    decq %rbp
    jnz .Lvec_loop

    # Remainder (n % 4)
    movq %r13, %rax
    andq $3, %rax
    testq %rax, %rax
    je .Lnext_j
    movq %rax, %rbp
.Lscalar_rem:
    movsd (%rsi), %xmm4
    mulsd %xmm0, %xmm4
    addsd (%rdi), %xmm4
    movsd %xmm4, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %rbp
    jnz .Lscalar_rem
    jmp .Lnext_j

.Lscalar_path:
    # Scalar only path (n small)
    movq %r9, %rdi
    movq %r13, %rax
    imulq %rcx, %rax
    leaq (%r15,%rax,8), %rsi
    movq %r13, %rbp

.Lscalar_loop:
    movsd (%rsi), %xmm4
    mulsd %xmm0, %xmm4
    addsd (%rdi), %xmm4
    movsd %xmm4, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %rbp
    jnz .Lscalar_loop

.Lnext_j:
    # Next j
    incq %rcx
    cmpq %r12, %rcx
    jge .Lnext_i

    # Update A pointer: next row (j), same column index i
    movq %r12, %rax
    imulq %rcx, %rax
    addq %rbx, %rax
    leaq (%r14,%rax,8), %r10
    jmp .Lj_loop

.Lnext_i:
    incq %rbx
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    addq $8, %rsp
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size trmm, .-trmm
