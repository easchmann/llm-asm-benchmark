.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Save non-volatile registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Function arguments (System V AMD64 ABI):
    # rdi = tsteps, rsi = n, rdx = A, rcx = B

    movq %rdi, %rbp          # %rbp = tsteps
    movq %rsi, %r15          # %r15 = n
    movq %rdx, %r12          # %r12 = A
    movq %rcx, %r13          # %r13 = B

    # Broadcast 1.0/3.0 to all YMM lanes
    vbroadcastsd .LC0(%rip), %ymm14

    # Precompute n-2 in elements (for loop bound)
    leaq -2(%r15), %r14      # %r14 = n-2

    # YMM register usage:
    # ymm14 = 1.0/3.0
    # ymm15 = ymm13 = ymm12 = ymm11 = ymm10 = ymm9 = ymm8 = scratch

.align 16
.L_outer_loop:
    testq %rbp, %rbp
    jz .L_done_tsteps

    # ---------- Step 1: B_i = (A_{i-1} + A_i + A_{i+1}) / 3 ----------
    # Process 4 doubles per iteration (i = 1, 5, 9, ...)
    xorq %rax, %rax          # %rax = i (element index)

.align 16
.L_loop1_vec:
    cmpq %r14, %rax
    jge .L_loop1_scalar

    # Load A[i-1], A[i], A[i+1] (256-bit each = 4 doubles)
    vmovupd (%r12,%rax,8), %ymm0       # A[i]
    vmovupd -8(%r12,%rax,8), %ymm1     # A[i-1]
    vmovupd 8(%r12,%rax,8), %ymm2      # A[i+1]

    vaddpd %ymm1, %ymm0, %ymm0         # A[i-1] + A[i]
    vaddpd %ymm2, %ymm0, %ymm0         # + A[i+1]
    vmulpd %ymm14, %ymm0, %ymm0        # * (1/3)
    vmovupd %ymm0, (%r13,%rax,8)       # Store to B[i]

    addq $4, %rax
    jmp .L_loop1_vec

.align 16
.L_loop1_scalar:
    cmpq %r15, %rax
    jge .L_step1_done

    # Scalar cleanup for last 1-3 elements
    vmovsd (%r12,%rax,8), %xmm0        # A[i]
    vmovsd -8(%r12,%rax,8), %xmm1      # A[i-1]
    vmovsd 8(%r12,%rax,8), %xmm2       # A[i+1]
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmulsd %xmm14, %xmm0, %xmm0
    vmovsd %xmm0, (%r13,%rax,8)
    incq %rax
    jmp .L_loop1_scalar

.L_step1_done:
    # ---------- Step 2: A_i = (B_{i-1} + B_i + B_{i+1}) / 3 ----------
    xorq %rax, %rax

.align 16
.L_loop2_vec:
    cmpq %r14, %rax
    jge .L_loop2_scalar

    vmovupd (%r13,%rax,8), %ymm0       # B[i]
    vmovupd -8(%r13,%rax,8), %ymm1     # B[i-1]
    vmovupd 8(%r13,%rax,8), %ymm2      # B[i+1]

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%rax,8)       # Store to A[i]

    addq $4, %rax
    jmp .L_loop2_vec

.align 16
.L_loop2_scalar:
    cmpq %r15, %rax
    jge .L_step2_done

    vmovsd (%r13,%rax,8), %xmm0
    vmovsd -8(%r13,%rax,8), %xmm1
    vmovsd 8(%r13,%rax,8), %xmm2
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmulsd %xmm14, %xmm0, %xmm0
    vmovsd %xmm0, (%r12,%rax,8)
    incq %rax
    jmp .L_loop2_scalar

.L_step2_done:
    decq %rbp
    jnz .L_outer_loop

.L_done_tsteps:
    # Restore registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .rodata
.align 32
.LC0:
    .long 0x55555555      # 1.0/3.0 as double (0x3FD5555555555555)
    .long 0x3FD55555
    .long 0x55555555
    .long 0x3FD55555
    .long 0x55555555
    .long 0x3FD55555
    .long 0x55555555
    .long 0x3FD55555

.size jacobi1d, .-jacobi1d
