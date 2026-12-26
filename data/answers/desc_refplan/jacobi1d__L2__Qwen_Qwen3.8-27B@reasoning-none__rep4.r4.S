    .text
    .globl jacobi1d
    .type jacobi1d, @function

    .section .rodata
    .align 32
.Lconst3:
    .long 0x40080000
    .long 0x40080000
    .long 0x40080000
    .long 0x40080000

    .text

jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Convert to half-steps: 2 * tsteps
    shlq $1, %rdi

    # r8 = 1 + ((n-2) & -4)
    movq %rsi, %r10
    decq %r10
    decq %r10
    andq $-4, %r10
    addq $1, %r10
    movq %r10, %r11

    # r10 = n - 1
    leaq -1(%rsi), %r10

    # Load 3.0 into ymm2
    vmovapd .Lconst3(%rip), %ymm2

    # Main loop over half-steps
.Lhalf_step:
    cmpq $0, %rdi
    jle .Ldone

    # Vector part: i from 1 while i < r11, step 4
    movq $1, %r12
.Lvec_loop:
    cmpq %r11, %r12
    jge .Lscalar_part

    # r12 = i
    # Compute 8*i
    movq %r12, %r13
    shlq $3, %r13

    # Addresses
    leaq -8(%rdx,%r13), %r14
    leaq (%rdx,%r13), %r15
    leaq 8(%rdx,%r13), %r16
    leaq (%rcx,%r13), %r17

    vmovupd (%r14), %ymm0
    vmovupd (%r15), %ymm1
    vmovupd (%r16), %ymm3

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vdivpd %ymm2, %ymm0, %ymm0

    vmovupd %ymm0, (%r17)

    addq $4, %r12
    jmp .Lvec_loop

.Lscalar_part:
    # r12 = first index not handled by vector
.Lscalar_loop:
    cmpq %r10, %r12
    jge .Lswap

    # r12 = i
    # Compute 8*i
    movq %r12, %r13
    shlq $3, %r13

    # Addresses
    leaq -8(%rdx,%r13), %r14
    leaq (%rdx,%r13), %r15
    leaq 8(%rdx,%r13), %r16
    leaq (%rcx,%r13), %r17

    movsd (%r14), %xmm0
    movsd (%r15), %xmm1
    addsd %xmm1, %xmm0
    movsd (%r16), %xmm1
    addsd %xmm1, %xmm0

    movsd .Lconst3(%rip), %xmm1
    divsd %xmm1, %xmm0

    movsd %xmm0, (%r17)

    incq %r12
    jmp .Lscalar_loop

.Lswap:
    xchgq %rdx, %rcx
    decq %rdi
    jmp .Lhalf_step

.Ldone:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
