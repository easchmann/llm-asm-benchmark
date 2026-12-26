    .text
    .globl jacobi1d
    .type jacobi1d, @function

    .section .rodata
.Ldouble3:
    .double 3.0
    .double 3.0
    .double 3.0
    .double 3.0

    .section .text

jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    # half_steps = 2 * tsteps
    addq %rdi, %rdi             # rdi = 2 * tsteps

    # Compute r8 = 1 + ((n - 2) & -4)
    # n is in rsi
    leaq -2(%rsi), %rax         # rax = n - 2
    andq $-4, %rax              # rax = (n-2) & -4
    leaq 1(%rax), %r8           # r8 = 1 + ((n-2) & -4)

    # Compute r9 = n - 1
    leaq -1(%rsi), %r9          # r9 = n - 1

    # Load 3.0 into ymm2
    vmovapd 16(%rip), %ymm2     # load 4 doubles (3.0)

    # Main loop over half-steps
.half_step_loop:
    testq %rdi, %rdi
    jle .end_half_steps

    # rdx = src, rcx = dst
    # Vector part: i from 1 while i < r8, step 4
    movq $1, %rax               # i = 1
    cmpq %r8, %rax
    jge .scalar_part

.vec_part_loop:
    # i is in rax
    # src + 8*i - 8
    vmovupd -8(%rdx,%rax,8), %ymm0
    vmovupd 0(%rdx,%rax,8), %ymm1
    vmovupd 8(%rdx,%rax,8), %ymm3

    # ymm0 + ymm1 + ymm3
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0

    # Divide by 3.0
    vdivpd %ymm2, %ymm0, %ymm0

    # Store to dst + 8*i
    vmovupd %ymm0, 0(%rcx,%rax,8)

    # Advance i by 4
    addq $4, %rax
    cmpq %r8, %rax
    jl .vec_part_loop

    # vzeroupper will be called at the end before ret

.scalar_part:
    # Scalar part: i while i < r9 (n-1)
    # If we came from vector part, rax is at r8 or beyond.
    # If vector part was skipped, rax = 1.

    cmpq %r9, %rax
    jge .half_step_done

.scalar_loop:
    # dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    # Load three doubles
    vmovsd -8(%rdx,%rax,8), %xmm0    # src[i-1]
    vmovsd 0(%rdx,%rax,8), %xmm1     # src[i]
    vmovsd 8(%rdx,%rax,8), %xmm2     # src[i+1]

    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0

    # Divide by 3.0
    vdivsd 0(%rip), %xmm0, %xmm0

    vmovsd %xmm0, 0(%rcx,%rax,8)

    incq %rax
    cmpq %r9, %rax
    jl .scalar_loop

.half_step_done:
    # Swap src and dst
    xchgq %rdx, %rcx
    decq %rdi
    jmp .half_step_loop

.end_half_steps:
    # After even number of half-steps, rdx and rcx are back to original A and B

    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
