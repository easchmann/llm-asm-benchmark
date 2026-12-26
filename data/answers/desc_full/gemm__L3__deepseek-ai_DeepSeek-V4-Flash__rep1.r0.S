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
    subq $40, %rsp

    # Arguments (System V):
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B

    movq %rdi, -32(%rbp)  # ni
    movq %rsi, -40(%rbp)  # nj
    movq %rdx, -48(%rbp)  # nk
    movsd %xmm0, -56(%rbp) # alpha
    movsd %xmm1, -64(%rbp) # beta
    movq %rcx, -72(%rbp)  # C
    movq %r8, -80(%rbp)   # A
    movq %r9, -88(%rbp)   # B

    # Load scalars into SSE registers
    movsd -56(%rbp), %xmm15  # alpha
    movsd -64(%rbp), %xmm14  # beta

    # Broadcast alpha and beta to ymm registers
    vpbroadcastd %xmm15, %ymm13  # alpha (as float for AVX)
    vpbroadcastd %xmm14, %ymm12  # beta

    # We'll use:
    # ymm0-ymm7 for computation
    # ymm13 = alpha, ymm12 = beta

    # Main loops
    # for i in 0..ni-1
    #   for j in 0..nj-1
    #     acc = C[i*nj + j] * beta
    #     for k in 0..nk-1
    #       acc += alpha * A[i*nk + k] * B[k*nj + j]
    #     C[i*nj + j] = acc

    movq -32(%rbp), %r15  # i loop counter
    xorl %r13d, %r13d     # i index

.Li_loop:
    cmpq %r15, %r13
    jge .Lend

    # For each i, loop over columns j
    movq -40(%rbp), %r14  # nj
    xorl %r12d, %r12d     # j index

.Lj_loop:
    cmpq %r14, %r12
    jge .Lnext_i

    # Compute address of C[i*nj + j]
    movq -72(%rbp), %rax
    movq %r13, %rbx
    imulq %r14, %rbx      # i * nj
    addq %r12, %rbx       # + j
    leaq (%rax,%rbx,8), %r10  # &C[i*nj + j]

    # Compute initial value: C[i*nj+j] * beta
    movsd (%r10), %xmm0
    vcvtsd2ss %xmm0, %xmm0, %xmm0
    vmulss %xmm12, %xmm0, %xmm0  # C*beta
    vcvtsi2ssq $1, %rdx, %xmm1    # temp (unused, but needed for vcvtsi2ssq)
    vxorps %xmm1, %xmm1, %xmm1
    vinsertf128 $1, %xmm0, %ymm1, %ymm8  # accumulator ymm8 = [beta*C, 0...]  (broadcast later)

    # For each column j, accumulate over k
    movq -48(%rbp), %rcx  # nk
    xorl %edx, %edx       # k index

.Lk_loop:
    cmpq %rcx, %rdx
    jge .Lstore

    # Compute address of A[i*nk + k]
    movq -80(%rbp), %rax
    movq %r13, %rbx
    imulq %rcx, %rbx      # i * nk
    addq %rdx, %rbx       # + k
    movdqu (%rax,%rbx,8), %ymm1  # load 4 doubles from A row (we'll process 4 at a time)

    # Compute address of B[k*nj + j]
    movq -88(%rbp), %rax
    movq %rdx, %rbx
    imulq %r14, %rbx      # k * nj
    addq %r12, %rbx       # + j
    movdqu (%rax,%rbx,8), %ymm2  # load 4 doubles from B column segment

    # Multiply element-wise
    vmulpd %ymm2, %ymm1, %ymm3  # A[i,k]*B[k,j]
    # Multiply by alpha
    vmulpd %ymm13, %ymm3, %ymm3
    # Add to accumulator
    vaddpd %ymm3, %ymm8, %ymm8

    addq $4, %rdx         # increment k by 4
    jmp .Lk_loop

.Lstore:
    # Horizontal sum of ymm8 (4 doubles) + scalar
    vperm2f128 $1, %ymm8, %ymm8, %ymm7
    vaddpd %ymm8, %ymm7, %ymm7
    vpermilpd $1, %ymm7, %ymm6
    vaddpd %ymm7, %ymm6, %ymm6
    vmovsd %xmm6, (%r10)   # store result back to C

    incq %r12
    jmp .Lj_loop

.Lnext_i:
    incq %r13
    jmp .Li_loop

.Lend:
    # Epilogue
    vzeroupper
    addq $40, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemm, .-gemm
.section .note.GNU-stack,"",@progbits
