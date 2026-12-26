    .section .rodata
    .align 8
.LC0:
    .double 0.125

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Each time step consists of an A->B and a B->A half-step.
    addq    %rdi, %rdi

    # r15 = 8*n*n, the byte distance between adjacent i-planes.
    movq    %rsi, %r15
    imulq   %rsi, %r15
    salq    $3, %r15

    vbroadcastsd .LC0(%rip), %ymm15

.Lhalf_step:
    movq    $1, %r8                  # i = 1

.Li_loop:
    movq    $1, %r9                  # j = 1

.Lj_loop:
    # Form 8*((i*n+j)*n), then the source and destination line pointers.
    movq    %r8, %rax
    imulq   %rsi, %rax
    addq    %r9, %rax
    imulq   %rsi, %rax
    movq    %rax, %r14
    leaq    (%rdx,%rax,8), %rax       # source line (i,j,0)
    leaq    (%rcx,%r14,8), %r14       # destination line (i,j,0)

    movq    %rax, %rbx
    subq    %r15, %rbx                # line (i-1,j,0)
    movq    %rax, %rbp
    addq    %r15, %rbp                # line (i+1,j,0)

    movq    %rsi, %r10
    salq    $3, %r10                  # 8*n
    movq    %rax, %r12
    subq    %r10, %r12                # line (i,j-1,0)
    movq    %rax, %r13
    addq    %r10, %r13                # line (i,j+1,0)

    # Vector k values are 1,5,... below 1+((n-2)&-4).
    movq    %rsi, %r11
    subq    $2, %r11
    andq    $-4, %r11
    incq    %r11

    movq    $1, %r10                  # k = 1

.Lvector_loop:
    cmpq    %r11, %r10
    jge     .Lscalar_setup

    vmovupd (%rax,%r10,8), %ymm0      # centre values
    vaddpd  %ymm0, %ymm0, %ymm1       # twice the centre values

    # Second difference along i.
    vmovupd (%rbp,%r10,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rbx,%r10,8), %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # Second difference along j.
    vmovupd (%r13,%r10,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r12,%r10,8), %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # Second difference along k.
    vmovupd 8(%rax,%r10,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  -8(%rax,%r10,8), %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovupd %ymm0, (%r14,%r10,8)

    addq    $4, %r10
    jmp     .Lvector_loop

.Lscalar_setup:
    leaq    -1(%rsi), %r11            # scalar loop stops at k = n-1

.Lscalar_loop:
    cmpq    %r11, %r10
    jge     .Lrow_done

    vmovsd  (%rax,%r10,8), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1

    # Second difference along i.
    vmovsd  (%rbp,%r10,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rbx,%r10,8), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    # Second difference along j.
    vmovsd  (%r13,%r10,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r12,%r10,8), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    # Second difference along k.
    vmovsd  8(%rax,%r10,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  -8(%rax,%r10,8), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    vmovsd  %xmm0, (%r14,%r10,8)

    incq    %r10
    jmp     .Lscalar_loop

.Lrow_done:
    # r11 is n-1 here, which is also the exclusive i/j bound.
    incq    %r9
    cmpq    %r11, %r9
    jl      .Lj_loop

    incq    %r8
    cmpq    %r11, %r8
    jl      .Li_loop

    xchgq   %rdx, %rcx                # swap source and destination
    decq    %rdi
    jnz     .Lhalf_step

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
