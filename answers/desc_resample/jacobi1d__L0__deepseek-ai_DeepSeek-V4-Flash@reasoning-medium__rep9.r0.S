    .text
    .globl jacobi1d
jacobi1d:
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12   # tsteps
    movq %rsi, %r13   # n
    movq %rdx, %r14   # A
    movq %rcx, %r15   # B

    # Load constant 1/3 into ymm15 (and xmm15)
    vbroadcastsd .Lcst(%rip), %ymm15

    xorq %r11, %r11   # t = 0

.Lt_loop:
    cmpq %r12, %r11
    jge .Lt_end

    # Phase 1: B[1..n-2] = (A[i-1] + A[i] + A[i+1])/3
    movq %r13, %r8
    subq $2, %r8          # m = n-2
    movq %r8, %r9
    shrq $2, %r9          # vector iterations = m/4
    movq %r8, %r10
    andq $3, %r10         # remainder = m%4

    # pointers for i = 1
    leaq (%r14), %rsi     # p_left = A
    leaq 8(%r14), %rdi    # p_mid = A+1
    leaq 16(%r14), %rdx   # p_right = A+2
    leaq 8(%r15), %rcx    # p_dest = B+1

    test %r9, %r9
    jz .Lscalar1

    movq %r9, %rax
.Lvec1:
    vmovupd (%rsi), %ymm0
    vmovupd (%rdi), %ymm1
    vmovupd (%rdx), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    addq $32, %rsi
    addq $32, %rdi
    addq $32, %rdx
    addq $32, %rcx
    decq %rax
    jnz .Lvec1

.Lscalar1:
    test %r10, %r10
    jz .Lphase1_done
    movq %r10, %rax
.Lscalar_loop1:
    vmovsd -8(%rdi), %xmm0   # A[i-1]
    vaddsd (%rdi), %xmm0, %xmm0
    vaddsd 8(%rdi), %xmm0, %xmm0
    vmulpd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx)     # B[i]
    addq $8, %rdi
    addq $8, %rcx
    decq %rax
    jnz .Lscalar_loop1
.Lphase1_done:

    # Phase 2: A[1..n-2] = (B[i-1] + B[i] + B[i+1])/3
    movq %r13, %r8
    subq $2, %r8          # m = n-2
    movq %r8, %r9
    shrq $2, %r9          # vector iterations
    movq %r8, %r10
    andq $3, %r10         # remainder

    # pointers for i = 1, using B as source and A as dest
    leaq (%r15), %rsi     # p_left = B
    leaq 8(%r15), %rdi    # p_mid = B+1
    leaq 16(%r15), %rdx   # p_right = B+2
    leaq 8(%r14), %rcx    # p_dest = A+1

    test %r9, %r9
    jz .Lscalar2

    movq %r9, %rax
.Lvec2:
    vmovupd (%rsi), %ymm0
    vmovupd (%rdi), %ymm1
    vmovupd (%rdx), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    addq $32, %rsi
    addq $32, %rdi
    addq $32, %rdx
    addq $32, %rcx
    decq %rax
    jnz .Lvec2

.Lscalar2:
    test %r10, %r10
    jz .Lphase2_done
    movq %r10, %rax
.Lscalar_loop2:
    vmovsd -8(%rdi), %xmm0   # B[i-1]
    vaddsd (%rdi), %xmm0, %xmm0
    vaddsd 8(%rdi), %xmm0, %xmm0
    vmulpd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx)     # A[i]
    addq $8, %rdi
    addq $8, %rcx
    decq %rax
    jnz .Lscalar_loop2
.Lphase2_done:

    incq %r11
    jmp .Lt_loop
.Lt_end:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret

    .section .rodata
    .align 8
.Lcst:
    .double 0.33333333333333331
    .section .note.GNU-stack,"",@progbits
