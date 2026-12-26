    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    // Save callee-saved registers we use
    pushq %rbx
    pushq %r13
    pushq %r14
    pushq %r15

    // Move arguments to callee-saved registers
    movq %rdi, %r13   // tsteps
    movq %rsi, %r14   // n
    movq %rdx, %r15   // A
    movq %rcx, %rbx   // B

    // total = n - 2
    leaq -2(%r14), %rax
    movq %rax, %r11   // total

    // Load constants
    vmovupd one_third_vec(%rip), %ymm4   // vector of 1/3
    vmovsd one_third_scalar(%rip), %xmm5 // scalar 1/3

    testq %r13, %r13
    jz .Ldone

.Louter_loop:
    // First pass: compute B from A
    movq $1, %r9          // i = 1
    movq %r11, %r10
    subq $3, %r10         // limit = total - 3
    cmpq %r10, %r9
    jg .Lscalar_B_start

.Lvector_B_loop:
    // Load A[i-1..i+2], A[i..i+3], A[i+1..i+4]
    vmovupd -8(%r15,%r9,8), %ymm0
    vmovupd (%r15,%r9,8), %ymm1
    vmovupd 8(%r15,%r9,8), %ymm2
    vaddpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm4, %ymm0, %ymm0
    // Store B[i..i+3]
    vmovupd %ymm0, (%rbx,%r9,8)
    addq $4, %r9
    cmpq %r10, %r9
    jle .Lvector_B_loop

.Lscalar_B_start:
    cmpq %r11, %r9
    jg .Lscalar_B_done
.Lscalar_B_loop:
    movsd -8(%r15,%r9,8), %xmm0
    addsd (%r15,%r9,8), %xmm0
    addsd 8(%r15,%r9,8), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, (%rbx,%r9,8)
    incq %r9
    cmpq %r11, %r9
    jle .Lscalar_B_loop
.Lscalar_B_done:

    // Second pass: compute A from B
    movq $1, %r9
    movq %r11, %r10
    subq $3, %r10
    cmpq %r10, %r9
    jg .Lscalar_A_start

.Lvector_A_loop:
    vmovupd -8(%rbx,%r9,8), %ymm0
    vmovupd (%rbx,%r9,8), %ymm1
    vmovupd 8(%rbx,%r9,8), %ymm2
    vaddpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%r9,8)
    addq $4, %r9
    cmpq %r10, %r9
    jle .Lvector_A_loop

.Lscalar_A_start:
    cmpq %r11, %r9
    jg .Lscalar_A_done
.Lscalar_A_loop:
    movsd -8(%rbx,%r9,8), %xmm0
    addsd (%rbx,%r9,8), %xmm0
    addsd 8(%rbx,%r9,8), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, (%r15,%r9,8)
    incq %r9
    cmpq %r11, %r9
    jle .Lscalar_A_loop
.Lscalar_A_done:

    decq %r13
    jnz .Louter_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %rbx
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 32
one_third_vec:
    .double 0.3333333333333333333333333, 0.3333333333333333333333333
    .double 0.3333333333333333333333333, 0.3333333333333333333333333
one_third_scalar:
    .double 0.3333333333333333333333333
