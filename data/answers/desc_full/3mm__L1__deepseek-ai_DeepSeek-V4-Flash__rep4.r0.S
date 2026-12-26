    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp            # align stack

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
    # r9  = E, 8(%rbp) = A, 16(%rbp) = B, 24(%rbp) = F,
    # 32(%rbp) = C, 40(%rbp) = D, 48(%rbp) = G

    movq %rdi, %r15           # ni
    movq %rsi, %r14           # nj
    movq %rdx, %r13           # nk
    movq %rcx, %r12           # nl
    movq %r8,  %rbx           # nm

    # -- Compute E (ni x nj) = A * B for a matrix multiply -- 
    movq %r9, %rax            # E base
    movq 8(%rbp), %r10        # A base
    movq 16(%rbp), %r11       # B base
    # Use zeroed YMM to reduce partially
    vxorps %ymm15, %ymm15, %ymm15

    xorq %r8, %r8             # i = 0
.Li_loop:
    xorq %r9, %r9             # j = 0
.Lj_loop:
    # For E[i][j], accumulate A[i][k]*B[k][j]
    vxorps %ymm0, %ymm0, %ymm0
    xorq %r10, %r10           # k = 0
.Lk_loop:
    movq %r10, %rcx
    imulq %r13, %rcx          # offset for k in A
    addq %r8, %rcx            # row i, col k
    shlq $3, %rcx             # double index
    vbroadcastsd (%r10,%rcx), %ymm1
    movq %r13, %rcx
    imulq %r10, %rcx          # row k
    addq %r9, %rcx            # col j
    shlq $3, %rcx
    vmovupd (%r11,%rcx), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    incq %r10
    cmpq %r13, %r10
    jl .Lk_loop

    movq %r8, %rcx
    imulq %r14, %rcx          # row i
    addq %r9, %rcx            # col j
    shlq $3, %rcx
    vmovupd %ymm0, (%rax,%rcx)

    incq %r9
    cmpq %r14, %r9
    jl .Lj_loop

    incq %r8
    cmpq %r15, %r8
    jl .Li_loop


    # -- Compute F (nj x nl) = C * D --
    movq 24(%rbp), %rax       # F base
    movq 32(%rbp), %r10       # C base
    movq 40(%rbp), %r11       # D base

    xorq %r8, %r8             # i = 0
.Li_loopF:
    xorq %r9, %r9             # j = 0
.Lj_loopF:
    vxorps %ymm0, %ymm0, %ymm0
    xorq %r10, %r10           # k = 0
.Lk_loopF:
    movq %r10, %rcx
    imulq %rbx, %rcx          # offset for row i in C (nm columns)
    addq %r8, %rcx            # row i, col k
    shlq $3, %rcx
    vbroadcastsd (%r10,%rcx), %ymm1
    movq %rbx, %rcx
    imulq %r10, %rcx          # row k in D
    addq %r9, %rcx            # col j
    shlq $3, %rcx
    vmovupd (%r11,%rcx), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    incq %r10
    cmpq %rbx, %r10
    jl .Lk_loopF

    movq %r8, %rcx
    imulq %r12, %rcx          # row i
    addq %r9, %rcx            # col j
    shlq $3, %rcx
    vmovupd %ymm0, (%rax,%rcx)

    incq %r9
    cmpq %r12, %r9
    jl .Lj_loopF

    incq %r8
    cmpq %r14, %r8
    jl .Li_loopF


    # -- Now compute G (ni x nl) = E * F --
    movq 48(%rbp), %rax       # G base
    movq %r9, %r10            # temporarily store E base (we need it)
    movq 24(%rbp), %r11       # F base

    xorq %r8, %r8             # i = 0
.Li_loopG:
    xorq %r9, %r9             # j = 0
.Lj_loopG:
    vxorps %ymm0, %ymm0, %ymm0
    xorq %r10, %r10           # k = 0
.Lk_loopG:
    # E[i][k] at address E + (i*nj + k)*8
    movq %r8, %rcx
    imulq %r14, %rcx          # i * nj
    addq %r10, %rcx           # + k
    shlq $3, %rcx
    vbroadcastsd (%r9,%rcx), %ymm1
    # F[k][j] at address F + (k*nl + j)*8
    movq %r10, %rcx
    imulq %r12, %rcx          # k * nl
    addq %r9, %rcx            # + j
    shlq $3, %rcx
    vmovupd (%r11,%rcx), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    incq %r10
    cmpq %r14, %r10           # nj = number of columns in E
    jl .Lk_loopG

    movq %r8, %rcx
    imulq %r12, %rcx          # i * nl
    addq %r9, %rcx            # + j
    shlq $3, %rcx
    vmovupd %ymm0, (%rax,%rcx)

    incq %r9
    cmpq %r12, %r9
    jl .Lj_loopG

    incq %r8
    cmpq %r15, %r8
    jl .Li_loopG


    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size mm3, .-mm3
