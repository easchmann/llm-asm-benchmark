    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    pushq %r12
    pushq %r13
    movq %rdi, %r12            # tsteps
    movq %rsi, %r13
    subq $2, %r13              # m = n-2

    # load constant 1/3 into ymm0
    leaq .L_one_third(%rip), %rax
    vbroadcastsd (%rax), %ymm0

    testq %r12, %r12
    jz .Lend

.Louter_loop:
    # ---- update B from A ----
    movq %r13, %r8
    movq %r8, %r9
    shrq $2, %r9               # vec = m/4
    movq %r8, %r10
    andq $3, %r10              # remainder (unused)
    xorq %r11, %r11            # j = 0
    testq %r9, %r9
    jz .Lscalar_loop1

.Lvec_loop1:
    # start_i = 1 + 4*j
    movq %r11, %rsi
    shlq $2, %rsi
    incq %rsi

    # v1 = A[start_i-1]
    leaq -8(%rdx,%rsi,8), %rax
    vmovupd (%rax), %ymm1
    # v2 = A[start_i]
    leaq (%rdx,%rsi,8), %rax
    vmovupd (%rax), %ymm2
    # v3 = A[start_i+1]
    leaq 8(%rdx,%rsi,8), %rax
    vmovupd (%rax), %ymm3

    vaddpd %ymm2, %ymm1, %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmulpd %ymm0, %ymm4, %ymm4

    # store to B[start_i]
    leaq (%rcx,%rsi,8), %rax
    vmovupd %ymm4, (%rax)

    incq %r11
    cmpq %r9, %r11
    jl .Lvec_loop1

.Lscalar_loop1:
    # start = 4*vec + 1
    movq %r9, %rsi
    shlq $2, %rsi
    incq %rsi
    cmpq %r13, %rsi
    jg .Lafter_loop1

.Lscalar_loop1_body:
    # i = rsi
    movq %rsi, %rdi
    # A[i-1]
    leaq -1(%rdi), %rax
    movsd (%rdx,%rax,8), %xmm1
    # A[i]
    movsd (%rdx,%rdi,8), %xmm2
    # A[i+1]
    leaq 1(%rdi), %rax
    movsd (%rdx,%rax,8), %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rcx,%rdi,8)

    incq %rsi
    cmpq %r13, %rsi
    jle .Lscalar_loop1_body

.Lafter_loop1:
    # ---- update A from B ----
    movq %r13, %r8
    movq %r8, %r9
    shrq $2, %r9
    movq %r8, %r10
    andq $3, %r10
    xorq %r11, %r11
    testq %r9, %r9
    jz .Lscalar_loop2

.Lvec_loop2:
    movq %r11, %rsi
    shlq $2, %rsi
    incq %rsi

    # v1 = B[start_i-1]
    leaq -8(%rcx,%rsi,8), %rax
    vmovupd (%rax), %ymm1
    # v2 = B[start_i]
    leaq (%rcx,%rsi,8), %rax
    vmovupd (%rax), %ymm2
    # v3 = B[start_i+1]
    leaq 8(%rcx,%rsi,8), %rax
    vmovupd (%rax), %ymm3

    vaddpd %ymm2, %ymm1, %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmulpd %ymm0, %ymm4, %ymm4

    # store to A[start_i]
    leaq (%rdx,%rsi,8), %rax
    vmovupd %ymm4, (%rax)

    incq %r11
    cmpq %r9, %r11
    jl .Lvec_loop2

.Lscalar_loop2:
    movq %r9, %rsi
    shlq $2, %rsi
    incq %rsi
    cmpq %r13, %rsi
    jg .Louter_continue

.Lscalar_loop2_body:
    movq %rsi, %rdi
    # B[i-1]
    leaq -1(%rdi), %rax
    movsd (%rcx,%rax,8), %xmm1
    # B[i]
    movsd (%rcx,%rdi,8), %xmm2
    # B[i+1]
    leaq 1(%rdi), %rax
    movsd (%rcx,%rax,8), %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdx,%rdi,8)

    incq %rsi
    cmpq %r13, %rsi
    jle .Lscalar_loop2_body

.Louter_continue:
    decq %r12
    jnz .Louter_loop

.Lend:
    popq %r13
    popq %r12
    ret

    .section .rodata
    .align 8
.L_one_third:
    .double 0.3333333333333333
    .section .note.GNU-stack,"",@progbits
