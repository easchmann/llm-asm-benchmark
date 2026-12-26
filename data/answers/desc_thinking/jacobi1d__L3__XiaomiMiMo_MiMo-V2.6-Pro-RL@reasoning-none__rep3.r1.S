    .section .rodata
    .align 32
.Lthird:
    .double 0.3333333333333333
    .double 0.3333333333333333
    .double 0.3333333333333333
    .double 0.3333333333333333

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq %rdi, %r15          # tsteps
    movq %rsi, %r14          # n
    movq %rdx, %rbx          # A
    movq %rcx, %r12          # B
    leaq -1(%rsi), %r13      # r13 = n-1

    vbroadcastsd .Lthird(%rip), %ymm15
    vmovsd       .Lthird(%rip), %xmm14

.Ltloop:
    testq %r15, %r15
    jz .Ldone

    # ======== B[i] = (A[i-1] + A[i] + A[i+1]) * (1/3), i = 1..n-2 ========
    movq $1, %r8

.Lbvec:
    movq %r8, %rax
    addq $4, %rax
    cmpq %r13, %rax
    jg .Lbscalar

    vmovupd -8(%rbx, %r8, 8), %ymm1   # A[i-1..i+2]
    vmovupd  (%rbx, %r8, 8), %ymm2   # A[i  ..i+3]
    vmovupd  8(%rbx, %r8, 8), %ymm3   # A[i+1..i+4]

    vaddpd %ymm3, %ymm1, %ymm4
    vaddpd %ymm2, %ymm4, %ymm4
    vmulpd %ymm15, %ymm4, %ymm4

    vmovupd %ymm4, (%r12, %r8, 8)

    addq $4, %r8
    cmpq %r13, %r8
    jl .Lbvec

.Lbscalar:
    cmpq %r13, %r8
    jge .Lb_done

.Lbscalar_loop:
    vmovsd -8(%rbx, %r8, 8), %xmm1
    vmovsd 8(%rbx, %r8, 8), %xmm2
    vaddsd %xmm2, %xmm1, %xmm3
    vmovsd (%rbx, %r8, 8), %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmulsd %xmm14, %xmm3, %xmm3
    vmovsd %xmm3, (%r12, %r8, 8)

    incq %r8
    cmpq %r13, %r8
    jl .Lbscalar_loop

.Lb_done:

    # ======== A[i] = (B[i-1] + B[i] + B[i+1]) * (1/3), i = 1..n-2 ========
    movq $1, %r8

.Lavec:
    movq %r8, %rax
    addq $4, %rax
    cmpq %r13, %rax
    jg .Lascalar

    vmovupd -8(%r12, %r8, 8), %ymm1
    vmovupd  (%r12, %r8, 8), %ymm2
    vmovupd  8(%r12, %r8, 8), %ymm3

    vaddpd %ymm3, %ymm1, %ymm4
    vaddpd %ymm2, %ymm4, %ymm4
    vmulpd %ymm15, %ymm4, %ymm4

    vmovupd %ymm4, (%rbx, %r8, 8)

    addq $4, %r8
    cmpq %r13, %r8
    jl .Lavec

.Lascalar:
    cmpq %r13, %r8
    jge .La_done

.Lascalar_loop:
    vmovsd -8(%r12, %r8, 8), %xmm1
    vmovsd 8(%r12, %r8, 8), %xmm2
    vaddsd %xmm2, %xmm1, %xmm3
    vmovsd (%r12, %r8, 8), %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmulsd %xmm14, %xmm3, %xmm3
    vmovsd %xmm3, (%rbx, %r8, 8)

    incq %r8
    cmpq %r13, %r8
    jl .Lascalar_loop

.La_done:

    decq %r15
    jmp .Ltloop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size jacobi1d, .-jacobi1d
