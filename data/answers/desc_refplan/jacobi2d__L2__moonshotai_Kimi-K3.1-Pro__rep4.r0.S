    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12

    # Two half-steps per Jacobi step.
    addq    %rdi, %rdi
    vbroadcastsd .LC0(%rip), %ymm15

.Lhalf_step:
    # Row pointers for i = 1:
    # rbx = source row i-1, r10 = source row i,
    # r12 = source row i+1, r11 = destination row i.
    movq    %rdx, %rbx
    leaq    (%rdx,%rsi,8), %r10
    leaq    (%r10,%rsi,8), %r12
    leaq    (%rcx,%rsi,8), %r11

    # r8 = i + 1, so the row loop continues while r8 < n.
    movl    $2, %r8d

.Lrow_loop:
    # Vector end: 1 + ((n - 2) & -4).
    movq    %rsi, %rax
    subq    $2, %rax
    andq    $-4, %rax
    addq    $1, %rax

    movl    $1, %r9d
    cmpq    %rax, %r9
    jge     .Lscalar_setup

.Lvector_loop:
    vmovupd (%r10,%r9,8), %ymm0
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0
    vaddpd  8(%r10,%r9,8), %ymm0, %ymm0
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)

    addq    $4, %r9
    cmpq    %rax, %r9
    jl      .Lvector_loop

.Lscalar_setup:
    # The vector bound is no longer needed; use rax for n - 1.
    leaq    -1(%rsi), %rax
    cmpq    %rax, %r9
    jge     .Lrow_advance

.Lscalar_loop:
    vmovsd  (%r10,%r9,8), %xmm0
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r9,8)

    incq    %r9
    cmpq    %rax, %r9
    jl      .Lscalar_loop

.Lrow_advance:
    leaq    (%rbx,%rsi,8), %rbx
    leaq    (%r10,%rsi,8), %r10
    leaq    (%r12,%rsi,8), %r12
    leaq    (%r11,%rsi,8), %r11

    incq    %r8
    cmpq    %rsi, %r8
    jl      .Lrow_loop

    # The destination becomes the source for the next half-step.
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .Lhalf_step

    popq    %r12
    popq    %rbx
    vzeroupper
    ret
    .size jacobi2d, .-jacobi2d

    .section .rodata
    .p2align 3
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
