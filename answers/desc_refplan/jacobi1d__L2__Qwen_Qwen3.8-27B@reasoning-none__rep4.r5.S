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

    # r8 = 1 + ((n-2) & -4) -- end of vector part
    movq %rsi, %r8
    subq $2, %r8
    andq $-4, %r8
    addq $1, %r8

    # r9 = n - 1 -- end of interior (exclusive)
    leaq -1(%rsi), %r9

    # Load 3.0 broadcast into ymm2
    vmovapd .Lconst3(%rip), %ymm2

    # Main loop over half-steps
.Lhalf_step:
    testq %rdi, %rdi
    jle .Ldone

    # Vector part: i from 1 while i < r8, step 4
    movq $1, %rax
.Lvec_loop:
    cmpq %r8, %rax
    jge .Lscalar_part

    # rax = i
    # Address offsets: src base + 8*(i-1), src base + 8*i, src base + 8*(i+1)
    leaq -8(%rdx,%rax,8), %r10
    leaq (%rdx,%rax,8), %r11
    leaq 8(%rdx,%rax,8), %r12
    leaq (%rcx,%rax,8), %r13

    vmovupd (%r10), %ymm0
    vmovupd (%r11), %ymm1
    vmovupd (%r12), %ymm3

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vdivpd %ymm2, %ymm0, %ymm0

    vmovupd %ymm0, (%r13)

    addq $4, %rax
    jmp .Lvec_loop

.Lscalar_part:
    # rax = first index not handled by vector (could be >= r9 if no scalar work)
.Lscalar_loop:
    cmpq %r9, %rax
    jge .Lswap

    # rax = i
    # Address offsets
    leaq -8(%rdx,%rax,8), %r10
    leaq (%rdx,%rax,8), %r11
    leaq 8(%rdx,%rax,8), %r12
    leaq (%rcx,%rax,8), %r13

    movsd (%r10), %xmm0
    movsd (%r11), %xmm1
    addsd %xmm1, %xmm0
    movsd (%r12), %xmm1
    addsd %xmm1, %xmm0

    movsd .Lconst3(%rip), %xmm1
    divsd %xmm1, %xmm0

    movsd %xmm0, (%r13)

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
