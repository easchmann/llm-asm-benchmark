    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    // Save callee-saved registers we use: r12, r13
    pushq %r12
    pushq %r13

    // tsteps in rdi, n in rsi, A in rdx, B in rcx
    movq %rdi, %r8      // tsteps
    movq %rsi, %r9      // n
    movq %rdx, %r10     // A
    movq %rcx, %r11     // B

    // r12 = n - 2 (number of interior elements)
    leaq -2(%rsi), %r12
    // r13 = n - 5 = r12 - 3 (last start index for vector loop)
    leaq -3(%r12), %r13

    // Broadcast 1/3 into ymm3
    vbroadcastsd .L_1_3(%rip), %ymm3

.Lloop_tsteps:
    // Update B from A
    movq $1, %rax
    // if interior_size < 4, skip vector B
    cmpq $4, %r12
    jl .Lscalar_B_start
.Lvec_B:
    cmpq %r13, %rax
    jg .Lscalar_B_start
    // Load A[s-1], A[s], A[s+1] as vectors
    leaq -1(%rax), %rdx
    vmovupd (%r10,%rdx,8), %ymm0
    vmovupd (%r10,%rax,8), %ymm1
    leaq 1(%rax), %rdx
    vmovupd (%r10,%rdx,8), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    addq $4, %rax
    jmp .Lvec_B

.Lscalar_B_start:
    cmpq %r12, %rax
    jg .Lafter_B
.Lscalar_B_loop:
    leaq -1(%rax), %rdx
    vmovsd (%r10,%rdx,8), %xmm0
    vmovsd (%r10,%rax,8), %xmm1
    leaq 1(%rax), %rdx
    vmovsd (%r10,%rdx,8), %xmm2
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmulsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, (%r11,%rax,8)
    incq %rax
    cmpq %r12, %rax
    jle .Lscalar_B_loop

.Lafter_B:
    // Update A from B
    movq $1, %rax
    cmpq $4, %r12
    jl .Lscalar_A_start
.Lvec_A:
    cmpq %r13, %rax
    jg .Lscalar_A_start
    leaq -1(%rax), %rdx
    vmovupd (%r11,%rdx,8), %ymm0
    vmovupd (%r11,%rax,8), %ymm1
    leaq 1(%rax), %rdx
    vmovupd (%r11,%rdx,8), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rax,8)
    addq $4, %rax
    jmp .Lvec_A

.Lscalar_A_start:
    cmpq %r12, %rax
    jg .Lafter_A
.Lscalar_A_loop:
    leaq -1(%rax), %rdx
    vmovsd (%r11,%rdx,8), %xmm0
    vmovsd (%r11,%rax,8), %xmm1
    leaq 1(%rax), %rdx
    vmovsd (%r11,%rdx,8), %xmm2
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmulsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%rax,8)
    incq %rax
    cmpq %r12, %rax
    jle .Lscalar_A_loop

.Lafter_A:
    decq %r8
    jg .Lloop_tsteps

    // Restore callee-saved registers
    vzeroupper
    popq %r13
    popq %r12
    ret

.section .rodata
.align 8
.L_1_3:
    .double 0.33333333333333333333
.size jacobi1d, .-jacobi1d
