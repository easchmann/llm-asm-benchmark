.globl gemm
gemm:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save alpha and beta
    vmovaps %xmm0, %xmm2          # alpha
    vmovaps %xmm1, %xmm3          # beta
    vbroadcastsd %xmm2, %ymm14    # alpha in all lanes
    vbroadcastsd %xmm3, %ymm15    # beta in all lanes

    # rdi = ni, rsi = nj, rdx = nk
    # rcx = C, r8 = A, r9 = B

    xorq %rbx, %rbx               # i = 0

outer_i_loop:
    cmpq %rdi, %rbx
    jge done_all

    # r13 = A + i*nk*8
    movq %r8, %r13
    movq %rbx, %r10
    imulq %rdx, %r10              # i*nk
    shlq $3, %r10
    addq %r10, %r13

    # r15 = C + i*nj*8
    movq %rcx, %r15
    movq %rbx, %r10
    imulq %rsi, %r10              # i*nj
    shlq $3, %r10
    addq %r10, %r15

    xorq %rbp, %rbp               # j = 0

vector_j_loop:
    # if j + 3 >= nj, exit vector loop
    leaq 3(%rbp), %r10
    cmpq %rsi, %r10
    jge scalar_tail_setup

    # j index preserved in rbp
    # k = 0, accumulator ymm0 = 0
    vxorps %ymm0, %ymm0, %ymm0
    xorq %r12, %r12               # k = 0

vector_k_loop:
    cmpq %rdx, %r12
    jge vector_k_done

    # a = A[i*nk + k]  -> broadcast
    movq %r13, %r10
    movq %r12, %r11
    shlq $3, %r11
    addq %r11, %r10               # addr of A[i][k]
    vbroadcastsd (%r10), %ymm1

    # load B[k*nj + j] ... +3
    movq %r9, %r10
    movq %r12, %r11
    imulq %rsi, %r11              # k*nj
    addq %rbp, %r11               # + j
    shlq $3, %r11
    addq %r11, %r10               # addr of B[k][j]
    vmovupd (%r10), %ymm2

    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    incq %r12
    jmp vector_k_loop

vector_k_done:
    # load C[i*nj+j] ... 
    movq %r15, %r10
    movq %rbp, %r11
    shlq $3, %r11
    addq %r11, %r10               # addr C[i][j]
    vmovupd (%r10), %ymm1

    # C = alpha*acc + beta*C
    vmulpd %ymm14, %ymm0, %ymm0
    vmulpd %ymm15, %ymm1, %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%r10)

    addq $4, %rbp
    jmp vector_j_loop

scalar_tail_setup:
    # j = (nj // 4) * 4
    movq %rsi, %rbp
    andq $-4, %rbp

scalar_j_loop:
    cmpq %rsi, %rbp
    jge next_i

    # sum = 0
    vxorpd %xmm0, %xmm0, %xmm0
    xorq %r12, %r12               # k = 0

scalar_k_loop:
    cmpq %rdx, %r12
    jge scalar_k_done

    # A[i][k]
    movq %r13, %r10
    movq %r12, %r11
    shlq $3, %r11
    addq %r11, %r10
    vmovsd (%r10), %xmm1

    # B[k][j]
    movq %r9, %r10
    movq %r12, %r11
    imulq %rsi, %r11              # k*nj
    addq %rbp, %r11
    shlq $3, %r11
    addq %r11, %r10
    vmovsd (%r10), %xmm2

    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %r12
    jmp scalar_k_loop

scalar_k_done:
    # C[i][j]
    movq %r15, %r10
    movq %rbp, %r11
    shlq $3, %r11
    addq %r11, %r10
    vmovsd (%r10), %xmm1

    vmovsd %xmm2, %xmm2, %xmm2    # zero out upper part – we use scalar ops
    vcvtsd2ss %xmm0, %xmm0, %xmm0 # not needed, just scalar
    vmulsd %xmm3, %xmm1, %xmm1    # beta * C
    vmulsd %xmm2, %xmm0, %xmm0    # alpha * sum
    vaddsd %xmm0, %xmm1, %xmm0
    vmovsd %xmm0, (%r10)

    incq %rbp
    jmp scalar_j_loop

next_i:
    incq %rbx
    jmp outer_i_loop

done_all:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
