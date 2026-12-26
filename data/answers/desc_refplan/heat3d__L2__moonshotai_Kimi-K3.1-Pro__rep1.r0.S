    .section .rodata
    .p2align 3
.LC0:
    .double 0.125

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r15 = 8*n*n, the byte size of one i-plane.
    movq    %rsi, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15

    # Each time step consists of an A->B and a B->A half-step.
    addq    %rdi, %rdi
    vbroadcastsd .LC0(%rip), %ymm15

.Lhalf_step:
    movq    $1, %r8                 # i = 1

.Li_loop:
    movq    $1, %r9                 # j = 1

.Lj_loop:
    # Form source and destination pointers to element (i,j,0).
    movq    %r8, %rax
    imulq   %rsi, %rax
    addq    %r9, %rax
    imulq   %rsi, %rax              # rax = (i*n+j)*n
    leaq    (%rcx,%rax,8), %r14     # destination line
    leaq    (%rdx,%rax,8), %rax     # source line

    movq    %rax, %rbx
    subq    %r15, %rbx              # line (i-1,j)
    movq    %rax, %rbp
    addq    %r15, %rbp              # line (i+1,j)

    movq    %rsi, %r11
    shlq    $3, %r11                # 8*n, the size of one j-line
    movq    %rax, %r12
    subq    %r11, %r12              # line (i,j-1)
    movq    %rax, %r13
    addq    %r11, %r13              # line (i,j+1)

    # Vector loop ends at k = 1 + ((n-2) & -4).
    movq    %rsi, %r11
    subq    $2, %r11
    andq    $-4, %r11
    incq    %r11
    movq    $1, %r10                # k = 1

.Lk_vector_test:
    cmpq    %r11, %r10
    jge     .Lk_scalar_start

    vmovupd (%rax,%r10,8), %ymm0    # centre values
    vaddpd  %ymm0, %ymm0, %ymm1     # 2*centre

    vmovupd (%rbp,%r10,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rbx,%r10,8), %ymm2, %ymm2   # D_i

    vmovupd (%r13,%r10,8), %ymm3
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%r12,%r10,8), %ymm3, %ymm3   # D_j

    vmovupd 8(%rax,%r10,8), %ymm4
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%rax,%r10,8), %ymm4, %ymm4 # D_k

    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%r10,8)

    addq    $4, %r10
    jmp     .Lk_vector_test

.Lk_scalar_start:
    movq    %rsi, %r11
    decq    %r11                    # scalar loop ends at k = n-1

.Lk_scalar_test:
    cmpq    %r11, %r10
    jge     .Lj_next

    vmovsd  (%rax,%r10,8), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1

    vmovsd  (%rbp,%r10,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rbx,%r10,8), %xmm2, %xmm2

    vmovsd  (%r13,%r10,8), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%r12,%r10,8), %xmm3, %xmm3

    vmovsd  8(%rax,%r10,8), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%rax,%r10,8), %xmm4, %xmm4

    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%r10,8)

    incq    %r10
    jmp     .Lk_scalar_test

.Lj_next:
    incq    %r9
    cmpq    %r11, %r9              # r11 is n-1 here
    jl      .Lj_loop

    incq    %r8
    cmpq    %r11, %r8
    jl      .Li_loop

    # Swap source and destination for the next half-step.
    movq    %rdx, %rax
    movq    %rcx, %rdx
    movq    %rax, %rcx

    subq    $1, %rdi
    jne     .Lhalf_step

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
