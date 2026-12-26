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
    movq %rsi, %rax
    decq %rax
    decq %rax
    andq $-4, %rax
    addq $1, %rax
    movq %rax, %r8

    # r9 = n - 1
    leaq -1(%rsi), %r9

    # Load 3.0 into ymm2
    vmovapd .Lconst3(%rip), %ymm2

    # Main loop over half-steps
.Lhalf_step:
    cmpq $0, %rdi
    jle .Ldone

    # Vector part: i from 1 while i < r8, step 4
    movq $1, %rax
.Lvec_loop:
    cmpq %r8, %rax
    jge .Lscalar_part

    # rax = i
    # Compute 8*i
    movq %rax, %r11
    shlq $3, %r11

    # Addresses
    leaq -8(%rdx,%r11), %r12
    leaq (%rdx,%r11), %r13
    leaq 8(%rdx,%r11), %r14
    leaq (%rcx,%r11), %r15

    vmovupd (%r12), %ymm0
    vmovupd (%r13), %ymm1
    vmovupd (%r14), %ymm3

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vdivpd %ymm2, %ymm0, %ymm0

    vmovupd %ymm0, (%r15)

    addq $4, %rax
    jmp .Lvec_loop

.Lscalar_part:
    # rax = first index not handled by vector
.Lscalar_loop:
    cmpq %r9, %rax
    jge .Lswap

    movq %rax, %r11
    shlq $3, %r11

    leaq -8(%rdx,%r11), %r12
    leaq (%rdx,%r11), %r13
    leaq 8(%rdx,%r11), %r14
    leaq (%rcx,%r11), %r15

    movsd (%r12), %xmm0
    movsd (%r13), %xmm1
    addsd %xmm1, %xmm0
    movsd (%r14), %xmm1
    addsd %xmm1, %xmm0

    movsd .Lconst3(%rip), %xmm1
    divsd %xmm1, %xmm0

    movsd %xmm0, (%r15)

    incq %rax
    jmp .Lscalar_loop

.Lswap:
    xchgq %rdx, %rcx
    decq %rdi
    jmp .Lhalf_step

.Ldone:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
