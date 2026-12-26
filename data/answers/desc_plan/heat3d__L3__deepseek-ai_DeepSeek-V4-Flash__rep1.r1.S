    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq %rsi, %rbx          # n
    movq %rdx, %r14          # A base
    movq %rcx, %r15          # B base

    # Compute strides in bytes
    leaq (%rbx,%rbx,8), %r12   # r12 = 8*n (j stride)
    movq %r12, %r13
    imulq %rbx, %r13            # r13 = 8*n*n (i stride)

    # Main loop over tsteps
.Louter_loop:
    # Sweep A -> B
    movq $1, %r8               # i = 1
    cmpq $1, %rbx              # if n <= 2, skip interior
    jle .Lend_sweep_AB

.Lloop_i_AB:
    movq $1, %r9               # j = 1
    cmpq %rbx, %r8
    jge .Lnext_i_AB

.Lloop_j_AB:
    # Compute pointer to A[i][j][1] and B[i][j][1]
    movq %r8, %rax
    imulq %rbx, %rax          # i*n
    addq %r9, %rax            # i*n + j
    imulq %rbx, %rax          # (i*n + j)*n
    shlq $3, %rax             # *8 bytes
    addq $8, %rax             # +8 for k=1 start

    movq %r14, %rdx
    addq %rax, %rdx           # A_base_ij (pointer to A[i][j][1])
    movq %r15, %rcx
    addq %rax, %rcx           # B_base_ij

    # k loop
    movq $1, %rsi             # k = 1
    movq %rbx, %rax
    subq $2, %rax             # n-2 (max k)
    cmpq $1, %rax
    jl .Lnext_j_AB

.Lloop_k_AB:
    # Check if we have at least 4 elements remaining
    leaq -1(%rbx), %rax       # n-1
    cmpq %rax, %rsi
    jge .Lscalar_tail_AB
    movq %rsi, %rdi
    addq $3, %rdi             # rsi+3
    movq %rbx, %rax
    subq $2, %rax             # n-2
    cmpq %rax, %rdi
    jg .Lscalar_tail_AB

    # Vector load: A[k-1], A[k], A[k+1]
    leaq -1(%rsi), %rax
    shlq $3, %rax             # (k-1)*8
    movq %rax, %r10

    vmovupd (%rdx,%rax), %ymm0        # A[k]
    subq $8, %rax
    vmovupd (%rdx,%rax), %ymm1        # A[k-1]
    addq $16, %rax
    vmovupd (%rdx,%rax), %ymm2        # A[k+1]

    # i-1 neighbor
    movq %r10, %rax
    subq %r13, %rax
    vmovupd (%rdx,%rax), %ymm3

    # i+1 neighbor
    movq %r10, %rax
    addq %r13, %rax
    vmovupd (%rdx,%rax), %ymm4

    # j-1 neighbor
    movq %r10, %rax
    subq %r12, %rax
    vmovupd (%rdx,%rax), %ymm5

    # j+1 neighbor
    movq %r10, %rax
    addq %r12, %rax
    vmovupd (%rdx,%rax), %ymm6

    # Sum neighbors: left+right + i-1+i+1 + j-1+j+1
    vaddpd %ymm1, %ymm2, %ymm7
    vaddpd %ymm3, %ymm7, %ymm7
    vaddpd %ymm4, %ymm7, %ymm7
    vaddpd %ymm5, %ymm7, %ymm7
    vaddpd %ymm6, %ymm7, %ymm7

    # Subtract 6*center
    movq $6, %rax
    vmovq %rax, %xmm8
    vpbroadcastq %xmm8, %ymm8
    vmulpd %ymm0, %ymm8, %ymm8
    vsubpd %ymm8, %ymm7, %ymm7

    # Multiply by 0.125
    movq $0x3FB0000000000000, %rax
    vmovq %rax, %xmm8
    vpbroadcastq %xmm8, %ymm8
    vmulpd %ymm8, %ymm7, %ymm7

    # B = A + result
    vaddpd %ymm0, %ymm7, %ymm7
    vmovupd %ymm7, (%rcx,%r10)

    # Advance k by 4
    addq $4, %rsi
    jmp .Lloop_k_AB

.Lscalar_tail_AB:
    cmpq %rbx, %rsi
    jge .Lnext_j_AB
    leaq -1(%rbx), %rax
    cmpq %rax, %rsi
    jge .Lnext_j_AB

    # Scalar processing of one element
    leaq -1(%rsi), %rax
    shlq $3, %rax
    movq %rax, %r10

    movsd (%rdx,%rax), %xmm0   # A[k]
    subq $8, %rax
    movsd (%rdx,%rax), %xmm1   # A[k-1]
    addq $16, %rax
    movsd (%rdx,%rax), %xmm2   # A[k+1]

    movq %r10, %rax
    subq %r13, %rax
    movsd (%rdx,%rax), %xmm3   # A[i-1][j][k]
    addq %r13, %rax
    addq %r13, %rax
    movsd (%rdx,%rax), %xmm4   # A[i+1][j][k]
    subq %r13, %rax

    movq %r10, %rax
    subq %r12, %rax
    movsd (%rdx,%rax), %xmm5   # A[i][j-1][k]
    addq %r12, %rax
    addq %r12, %rax
    movsd (%rdx,%rax), %xmm6   # A[i][j+1][k]

    vaddsd %xmm1, %xmm2, %xmm7
    vaddsd %xmm3, %xmm7, %xmm7
    vaddsd %xmm4, %xmm7, %xmm7
    vaddsd %xmm5, %xmm7, %xmm7
    vaddsd %xmm6, %xmm7, %xmm7

    movq $6, %rax
    cvtsi2sd %rax, %xmm8
    mulsd %xmm0, %xmm8
    subsd %xmm8, %xmm7

    movq $0x3FB0000000000000, %rax
    movq %rax, %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm0, %xmm7
    movsd %xmm7, (%rcx,%r10)

    incq %rsi
    jmp .Lscalar_tail_AB

.Lnext_j_AB:
    incq %r9
    cmpq %rbx, %r9
    jl .Lloop_j_AB

.Lnext_i_AB:
    incq %r8
    cmpq %rbx, %r8
    jl .Lloop_i_AB

.Lend_sweep_AB:

    # Sweep B -> A (same logic, swap source/dest)
    movq $1, %r8
    cmpq $1, %rbx
    jle .Lend_sweep_BA

.Lloop_i_BA:
    movq $1, %r9
    cmpq %rbx, %r8
    jge .Lnext_i_BA

.Lloop_j_BA:
    # Compute pointer to B[i][j][1] and A[i][j][1]
    movq %r8, %rax
    imulq %rbx, %rax
    addq %r9, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    addq $8, %rax

    movq %r15, %rdx
    addq %rax, %rdx           # B_base_ij (source)
    movq %r14, %rcx
    addq %rax, %rcx           # A_base_ij (dest)

    movq $1, %rsi
    movq %rbx, %rax
    subq $2, %rax
    cmpq $1, %rax
    jl .Lnext_j_BA

.Lloop_k_BA:
    # Check if we have at least 4 elements
    leaq -1(%rbx), %rax
    cmpq %rax, %rsi
    jge .Lscalar_tail_BA
    movq %rsi, %rdi
    addq $3, %rdi
    movq %rbx, %rax
    subq $2, %rax
    cmpq %rax, %rdi
    jg .Lscalar_tail_BA

    leaq -1(%rsi), %rax
    shlq $3, %rax
    movq %rax, %r10

    vmovupd (%rdx,%rax), %ymm0
    subq $8, %rax
    vmovupd (%rdx,%rax), %ymm1
    addq $16, %rax
    vmovupd (%rdx,%rax), %ymm2

    movq %r10, %rax
    subq %r13, %rax
    vmovupd (%rdx,%rax), %ymm3
    addq %r13, %rax
    addq %r13, %rax
    vmovupd (%rdx,%rax), %ymm4
    subq %r13, %rax

    movq %r10, %rax
    subq %r12, %rax
    vmovupd (%rdx,%rax), %ymm5
    addq %r12, %rax
    addq %r12, %rax
    vmovupd (%rdx,%rax), %ymm6

    vaddpd %ymm1, %ymm2, %ymm7
    vaddpd %ymm3, %ymm7, %ymm7
    vaddpd %ymm4, %ymm7, %ymm7
    vaddpd %ymm5, %ymm7, %ymm7
    vaddpd %ymm6, %ymm7, %ymm7

    movq $6, %rax
    vmovq %rax, %xmm8
    vpbroadcastq %xmm8, %ymm8
    vmulpd %ymm0, %ymm8, %ymm8
    vsubpd %ymm8, %ymm7, %ymm7

    movq $0x3FB0000000000000, %rax
    vmovq %rax, %xmm8
    vpbroadcastq %xmm8, %ymm8
    vmulpd %ymm8, %ymm7, %ymm7
    vaddpd %ymm0, %ymm7, %ymm7

    vmovupd %ymm7, (%rcx,%r10)

    addq $4, %rsi
    jmp .Lloop_k_BA

.Lscalar_tail_BA:
    cmpq %rbx, %rsi
    jge .Lnext_j_BA
    leaq -1(%rbx), %rax
    cmpq %rax, %rsi
    jge .Lnext_j_BA

    leaq -1(%rsi), %rax
    shlq $3, %rax
    movq %rax, %r10

    movsd (%rdx,%rax), %xmm0
    subq $8, %rax
    movsd (%rdx,%rax), %xmm1
    addq $16, %rax
    movsd (%rdx,%rax), %xmm2

    movq %r10, %rax
    subq %r13, %rax
    movsd (%rdx,%rax), %xmm3
    addq %r13, %rax
    addq %r13, %rax
    movsd (%rdx,%rax), %xmm4
    subq %r13, %rax

    movq %r10, %rax
    subq %r12, %rax
    movsd (%rdx,%rax), %xmm5
    addq %r12, %rax
    addq %r12, %rax
    movsd (%rdx,%rax), %xmm6

    vaddsd %xmm1, %xmm2, %xmm7
    vaddsd %xmm3, %xmm7, %xmm7
    vaddsd %xmm4, %xmm7, %xmm7
    vaddsd %xmm5, %xmm7, %xmm7
    vaddsd %xmm6, %xmm7, %xmm7

    movq $6, %rax
    cvtsi2sd %rax, %xmm8
    mulsd %xmm0, %xmm8
    subsd %xmm8, %xmm7

    movq $0x3FB0000000000000, %rax
    movq %rax, %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm0, %xmm7
    movsd %xmm7, (%rcx,%r10)

    incq %rsi
    jmp .Lscalar_tail_BA

.Lnext_j_BA:
    incq %r9
    cmpq %rbx, %r9
    jl .Lloop_j_BA

.Lnext_i_BA:
    incq %r8
    cmpq %rbx, %r8
    jl .Lloop_i_BA

.Lend_sweep_BA:
    decq %rdi
    jg .Louter_loop

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size heat3d, .-heat3d
