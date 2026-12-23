.globl gemm
gemm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    movq %rdi, %r12        # ni
    movq %rsi, %r13        # nj
    movq %rdx, %r14        # nk
    movq %r8,  %r15        # A base
    movq %r9,  %rbp        # B base
    movq %rcx, %rdi        # C base

    xorl %ebx, %ebx        # i = 0
.Louter_i:
    cmpq %r12, %rbx
    jge .Lend_outer

    # rowA = A + i*nk*8
    movq %rbx, %rax
    imulq %r14, %rax
    shlq $3, %rax
    addq %r15, %rax
    movq %rax, %rdx        # rowA pointer (rdx)

    # rowC = C + i*nj*8
    movq %rbx, %rcx
    imulq %r13, %rcx
    shlq $3, %rcx
    addq %rdi, %rcx        # rowC pointer (rcx)

    xorl %esi, %esi        # j = 0
.Lmiddle_j:
    # process columns in pairs
    leaq 1(%rsi), %rax
    cmpq %r13, %rax
    jge .Lscalar_tail_j

    # -- vector part: j and j+1 --
    # B pointer for k=0: B + j*8
    movq %rsi, %rax
    shlq $3, %rax
    addq %rbp, %rax
    movq %rax, %r8         # B_row_ptr

    # zero accumulators (two doubles)
    vxorpd %ymm2, %ymm2, %ymm2

    xorl %r9d, %r9d        # k = 0
.Linner_k_vector:
    cmpq %r14, %r9
    jge .Lfinish_pair

    # load A[i][k] (scalar) and broadcast
    vmovsd (%rdx,%r9,8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # load B[k][j], B[k][j+1]
    vmovupd (%r8), %ymm4

    # accumulate
    vfmadd231pd %ymm3, %ymm4, %ymm2

    # advance B pointer by nj*8 for next k
    movq %r13, %rax
    shlq $3, %rax
    addq %rax, %r8

    incq %r9
    jmp .Linner_k_vector

.Lfinish_pair:
    # reduce ymm2: sum of two lanes -> scalar in xmm2
    vpermilpd $1, %ymm2, %ymm3
    vaddsd %xmm3, %xmm2, %xmm2

    # compute C[i][j] and C[i][j+1]
    # load two doubles from C
    movq %rsi, %rax
    shlq $3, %rax
    addq %rcx, %rax        # ptr to C[i][j]
    vmovupd (%rax), %ymm4

    # multiply C by beta
    vbroadcastsd %xmm1, %ymm5
    vmulpd %ymm5, %ymm4, %ymm4

    # alpha * sum
    vbroadcastsd %xmm0, %ymm5
    vmulpd %ymm5, %ymm2, %ymm2   # alpha * dotprod (replicate to both lanes)

    # vector add and store
    vaddpd %ymm4, %ymm2, %ymm4
    vmovupd %ymm4, (%rax)

    addq $2, %rsi
    jmp .Lmiddle_j

.Lscalar_tail_j:
    # single column (odd nj)
    cmpq %r13, %rsi
    jge .Lnext_i

    # B pointer for k=0
    movq %rsi, %rax
    shlq $3, %rax
    addq %rbp, %rax
    movq %rax, %r8

    vxorpd %xmm2, %xmm2, %xmm2   # scalar accumulator

    xorl %r9d, %r9d
.Linner_k_scalar:
    cmpq %r14, %r9
    jge .Lfinish_scalar

    vmovsd (%rdx,%r9,8), %xmm3
    vmovsd (%r8), %xmm4
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2

    movq %r13, %rax
    shlq $3, %rax
    addq %rax, %r8
    incq %r9
    jmp .Linner_k_scalar

.Lfinish_scalar:
    # C[i][j] = beta*C[i][j] + alpha*sum
    movq %rsi, %rax
    shlq $3, %rax
    addq %rcx, %rax
    vmovsd (%rax), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rax)

    incq %rsi
    jmp .Lscalar_tail_j

.Lnext_i:
    incq %rbx
    jmp .Louter_i

.Lend_outer:
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
