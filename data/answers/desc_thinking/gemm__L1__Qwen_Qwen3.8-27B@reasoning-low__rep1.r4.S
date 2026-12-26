.text
.globl gemm
.type gemm, @function

gemm:
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    pushq %r11
    pushq %rbx
    subq $32, %rsp

    # Save alpha and beta to stack
    movsd %xmm0, (%rsp)         # alpha at rsp+0
    movsd %xmm1, 8(%rsp)        # beta at rsp+8

    # Save arguments to callee-saved registers
    movq %rdi, %r12             # r12 = ni
    movq %rsi, %r13             # r13 = nj
    movq %rdx, %r14             # r14 = nk
    movq %rcx, %r15             # r15 = C
    movq %r8, %r10              # r10 = A
    movq %r9, %r11              # r11 = B

    # Broadcast alpha to ymm3
    vbroadcastsd (%rsp), %ymm3

    # Outer loop: i from 0 to ni-1
    decq %r12
    js .Ldone

.Li_loop:
    # Compute &A[i][0] = A + i * nk * 8
    movq %r12, %rax
    imulq %r14, %rax
    salq $3, %rax
    addq %r10, %rax             # rax = &A[i][0]

    # Compute &C[i][0] = C + i * nj * 8
    movq %r12, %rbx
    imulq %r13, %rbx
    salq $3, %rbx
    addq %r15, %rbx             # rbx = &C[i][0]

    # Save A row start
    movq %rax, 16(%rsp)

    # Vectorized part: nj/4 groups of 4 columns
    movq %r13, %rcx
    shrq $2, %rcx               # rcx = nj / 4
    jz .Lscalar_start

    xorl %edx, %edx            # rdx = 0 (j-group index)

.Lvec_j:
    # Restore A row pointer for this j-group
    movq 16(%rsp), %rax

    # Compute byte offset: rdx * 32
    movq %rdx, %rsi
    salq $5, %rsi               # rsi = rdx * 32

    # acc = beta * C[i][j*4 .. j*4+3]
    vmovupd (%rbx, %rsi), %ymm0
    vbroadcastsd 8(%rsp), %ymm1
    vmulpd %ymm1, %ymm0, %ymm0

    # k loop
    xorl %r8d, %r8d            # k = 0
    leaq (%r11, %rsi), %rdi    # rdi = &B[0][j*4]

.Lk_vec:
    vbroadcastsd (%rax), %ymm1     # A[i][k]
    vmulpd %ymm3, %ymm1, %ymm1    # alpha * A[i][k]
    vmovupd (%rdi), %ymm2         # B[k][j*4..j*4+3]
    vmulpd %ymm1, %ymm2, %ymm2    # (alpha*A) * B
    vaddpd %ymm2, %ymm0, %ymm0    # acc +=

    addq $8, %rax
    leaq (%rdi, %r13, 8), %rdi
    incq %r8
    cmpq %r14, %r8
    jl .Lk_vec

    # Store result
    vmovupd %ymm0, (%rbx, %rsi)

    # Next j-group
    incq %rdx
    cmpq %rcx, %rdx
    jl .Lvec_j

    # Fall through to handle remaining scalar columns

.Lscalar_start:
    # Handle nj % 4 remaining columns
    movq %r13, %rdx
    andq $3, %rdx               # rdx = nj % 4
    jz .Li_next

    # First scalar column = (nj/4)*4
    movq %r13, %rsi
    andq $-4, %rsi              # rsi = (nj/4)*4

.Lscalar_col:
    # Reset A row pointer
    movq 16(%rsp), %rax

    # acc = beta * C[i][col]
    vmovsd (%rbx, %rsi, 8), %xmm0
    vmulsd 8(%rsp), %xmm0, %xmm0

    # k loop
    xorl %r8d, %r8d
    leaq (%r11, %rsi, 8), %rdi  # &B[0][col]

.Lscalar_k:
    vmovsd (%rax), %xmm1
    vmulsd (%rsp), %xmm1, %xmm1  # * alpha
    vmulsd (%rdi), %xmm1, %xmm1  # * B[k][col]
    vaddsd %xmm1, %xmm0, %xmm0   # acc +=

    addq $8, %rax
    leaq (%rdi, %r13, 8), %rdi
    incq %r8
    cmpq %r14, %r8
    jl .Lscalar_k

    # Store
    vmovsd %xmm0, (%rbx, %rsi, 8)

    # Next column
    incq %rsi
    decq %rdx
    jnz .Lscalar_col

.Li_next:
    decq %r12
    jns .Li_loop

.Ldone:
    vzeroupper
    addq $32, %rsp
    popq %rbx
    popq %r11
    popq %r10
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret

.size gemm, .-gemm
