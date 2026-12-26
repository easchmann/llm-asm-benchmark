.file "gemm.s"
.text
.globl gemm
.type gemm, @function

gemm:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments (System V):
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B

    # Save arguments
    movq %rdi, %r15      # ni
    movq %rsi, %r14      # nj
    movq %rdx, %r13      # nk
    movsd %xmm0, %xmm15  # alpha
    movsd %xmm1, %xmm14  # beta

    # Broadcast alpha and beta to ymm registers
    vbroadcastss %xmm15, %ymm13  # alpha (as float, but we'll convert)
    vbroadcastss %xmm14, %ymm12  # beta

    # Also need alpha and beta as doubles for scalar ops
    # (we'll use xmm13 and xmm14 as scalar doubles)
    vcvtsd2ss %xmm15, %xmm15, %xmm15  # alpha as scalar float (not used much)
    vcvtsd2ss %xmm14, %xmm14, %xmm14  # beta as scalar float

    # Main loops
    # for i in 0..ni-1
    xorl %ebx, %ebx     # i = 0

.Li_loop:
    cmpq %r15, %rbx
    jge .Lend

    # for j in 0..nj-1
    xorl %r12d, %r12d   # j = 0

.Lj_loop:
    cmpq %r14, %r12
    jge .Lnext_i

    # Compute address of C[i*nj + j]
    movq %rcx, %rax
    movq %rbx, %rdi
    imulq %r14, %rdi    # i * nj
    addq %r12, %rdi     # + j
    leaq (%rax,%rdi,8), %r10  # &C[i*nj + j]

    # Load C[i*nj + j] and multiply by beta
    movsd (%r10), %xmm0
    mulsd %xmm14, %xmm0  # C * beta

    # Initialize accumulator (scalar) with C*beta
    movsd %xmm0, -8(%rbp)  # store as double

    # For each k, accumulate
    xorl %eax, %eax     # k = 0

.Lk_loop:
    cmpq %r13, %rax
    jge .Lstore

    # 4-way unrolled loop for k (process 4 k values at once)
    cmpq $4, %r13
    jl .Lk_scalar

    # Check if we have at least 4 k's remaining
    movq %r13, %rdx
    subq %rax, %rdx
    cmpq $4, %rdx
    jl .Lk_scalar

    # Load A[i*nk + k] block (4 doubles)
    movq %r8, %rsi
    movq %rbx, %rdi
    imulq %r13, %rdi    # i * nk
    addq %rax, %rdi     # + k
    leaq (%rsi,%rdi,8), %r11
    vmovupd (%r11), %ymm0  # ymm0 = A[i][k..k+3]

    # Load B[k*nj + j] block (4 doubles) - but this is row of B, not column
    # Since B is row-major, B[k][j] is at B[k*nj + j], but for k..k+3 we have
    # B[k][j], B[k+1][j], B[k+2][j], B[k+3][j] which are not contiguous.
    # We need to gather or handle this differently.
    # For simplicity, we'll process k one at a time (scalar k loop)
    # to avoid incorrect vectorization.

.Lk_scalar:
    # Compute address of A[i*nk + k]
    movq %r8, %rsi
    movq %rbx, %rdi
    imulq %r13, %rdi    # i * nk
    addq %rax, %rdi     # + k
    leaq (%rsi,%rdi,8), %r11  # &A[i*nk + k]

    # Compute address of B[k*nj + j]
    movq %r9, %rsi
    movq %rax, %rdi
    imulq %r14, %rdi    # k * nj
    addq %r12, %rdi     # + j
    leaq (%rsi,%rdi,8), %r11  # &B[k*nj + j]

    # Load A[i][k] and B[k][j]
    movsd (%r11), %xmm0
    movsd (%r11), %xmm1  # B[k][j] comes later, but same index? No, A and B are different
    # Actually need separate loads
    movq %r8, %rsi
    movq %rbx, %rdi
    imulq %r13, %rdi
    addq %rax, %rdi
    movsd (%rsi,%rdi,8), %xmm0  # A[i][k]

    movq %r9, %rsi
    movq %rax, %rdi
    imulq %r14, %rdi
    addq %r12, %rdi
    movsd (%rsi,%rdi,8), %xmm1  # B[k][j]

    # acc += alpha * A[i][k] * B[k][j]
    mulsd %xmm15, %xmm0  # alpha * A
    mulsd %xmm1, %xmm0   # * B
    addsd -8(%rbp), %xmm0
    movsd %xmm0, -8(%rbp)  # store back

    incq %rax           # k++
    jmp .Lk_loop

.Lstore:
    # Store result back to C[i*nj + j]
    movsd -8(%rbp), %xmm0
    movsd %xmm0, (%r10)

    incq %r12
    jmp .Lj_loop

.Lnext_i:
    incq %rbx
    jmp .Li_loop

.Lend:
    # Epilogue
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemm, .-gemm
.section .note.GNU-stack,"",@progbits
