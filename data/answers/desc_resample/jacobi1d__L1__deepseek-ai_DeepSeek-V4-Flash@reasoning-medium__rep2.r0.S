.globl jacobi1d
.type jacobi1d, @function
.section .text
jacobi1d:
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save parameters
    movq %rdi, %r8      # tsteps
    movq %rsi, %r9      # n
    movq %rdx, %r10     # A
    movq %rcx, %r11     # B

    # Load constant 1/3 into ymm15 for vector operations
    leaq .Lone_third(%rip), %rax
    vbroadcastsd (%rax), %ymm15

    # Precompute limits
    leaq -2(%r9), %r12   # r12 = n-2
    leaq -5(%r9), %r14   # r14 = n-5 (vector loop upper bound)

    testq %r8, %r8
    jz .Ldone

.Ltloop:
    # Step 1: update B from A
    movq $1, %r13        # i = 1
    cmpq %r14, %r13
    jg .Lscalar_b

.Lvec_b:
    # v0 = A[i-1], v1 = A[i], v2 = A[i+1]
    leaq -8(%r13), %rax
    shlq $3, %rax
    addq %r10, %rax
    vmovupd (%rax), %ymm0

    leaq (%r13), %rax
    shlq $3, %rax
    addq %r10, %rax
    vmovupd (%rax), %ymm1

    leaq 1(%r13), %rax
    shlq $3, %rax
    addq %r10, %rax
    vmovupd (%rax), %ymm2

    vaddpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0

    # Store to B[i]
    leaq (%r13), %rax
    shlq $3, %rax
    addq %r11, %rax
    vmovupd %ymm0, (%rax)

    addq $4, %r13
    cmpq %r14, %r13
    jle .Lvec_b

.Lscalar_b:
    cmpq %r12, %r13
    jg .Lstep2

.Lscalar_b_loop:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    leaq -8(%r13), %rax
    shlq $3, %rax
    addq %r10, %rax
    movsd (%rax), %xmm0

    leaq (%r13), %rax
    shlq $3, %rax
    addq %r10, %rax
    addsd (%rax), %xmm0

    leaq 1(%r13), %rax
    shlq $3, %rax
    addq %r10, %rax
    addsd (%rax), %xmm0

    mulsd .Lone_third(%rip), %xmm0

    leaq (%r13), %rax
    shlq $3, %rax
    addq %r11, %rax
    movsd %xmm0, (%rax)

    incq %r13
    cmpq %r12, %r13
    jle .Lscalar_b_loop

.Lstep2:
    # Step 2: update A from B
    movq $1, %r13        # i = 1
    cmpq %r14, %r13
    jg .Lscalar_a

.Lvec_a:
    # v0 = B[i-1], v1 = B[i], v2 = B[i+1]
    leaq -8(%r13), %rax
    shlq $3, %rax
    addq %r11, %rax
    vmovupd (%rax), %ymm0

    leaq (%r13), %rax
    shlq $3, %rax
    addq %r11, %rax
    vmovupd (%rax), %ymm1

    leaq 1(%r13), %rax
    shlq $3, %rax
    addq %r11, %rax
    vmovupd (%rax), %ymm2

    vaddpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0

    # Store to A[i]
    leaq (%r13), %rax
    shlq $3, %rax
    addq %r10, %rax
    vmovupd %ymm0, (%rax)

    addq $4, %r13
    cmpq %r14, %r13
    jle .Lvec_a

.Lscalar_a:
    cmpq %r12, %r13
    jg .Lend_tstep

.Lscalar_a_loop:
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    leaq -8(%r13), %rax
    shlq $3, %rax
    addq %r11, %rax
    movsd (%rax), %xmm0

    leaq (%r13), %rax
    shlq $3, %rax
    addq %r11, %rax
    addsd (%rax), %xmm0

    leaq 1(%r13), %rax
    shlq $3, %rax
    addq %r11, %rax
    addsd (%rax), %xmm0

    mulsd .Lone_third(%rip), %xmm0

    leaq (%r13), %rax
    shlq $3, %rax
    addq %r10, %rax
    movsd %xmm0, (%rax)

    incq %r13
    cmpq %r12, %r13
    jle .Lscalar_a_loop

.Lend_tstep:
    decq %r8
    jnz .Ltloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret

.section .rodata
.align 8
.Lone_third:
    .double 0.33333333333333333333
