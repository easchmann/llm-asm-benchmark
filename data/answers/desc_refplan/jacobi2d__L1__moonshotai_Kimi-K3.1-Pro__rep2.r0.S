    .section .rodata
    .align 8
.LC_0_2:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12

    # Execute two half-steps per time step.
    addq    %rdi, %rdi

    # Keep n-1 in rsi.  Thus 8 + 8*rsi is the row stride 8*n,
    # and rsi itself is the exclusive interior row/column limit.
    decq    %rsi

    vbroadcastsd .LC_0_2(%rip), %ymm15

    # Vector loop limit: 1 + ((n-2) & -4).
    movq    %rsi, %rax
    decq    %rax
    andq    $-4, %rax
    incq    %rax

.Lhalf_step:
    # rbx = source row i-1, r10 = source row i,
    # r12 = source row i+1, r11 = destination row i.
    # Initially i = 1.
    movq    %rdx, %rbx
    leaq    8(%rdx,%rsi,8), %r10
    leaq    8(%r10,%rsi,8), %r12
    leaq    8(%rcx,%rsi,8), %r11

    movl    $1, %r8d

.Lrow_loop:
    movl    $1, %r9d

.Lvector_test:
    cmpq    %rax, %r9
    jge     .Lscalar_test

    vmovupd (%r10,%r9,8), %ymm0
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0
    vaddpd   8(%r10,%r9,8), %ymm0, %ymm0
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)

    addq    $4, %r9
    jmp     .Lvector_test

.Lscalar_test:
    cmpq    %rsi, %r9
    jge     .Lrow_done

    vmovsd  (%r10,%r9,8), %xmm0
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd   8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r9,8)

    incq    %r9
    jmp     .Lscalar_test

.Lrow_done:
    # Advance all four pointers by 8*n bytes.
    leaq    8(%rbx,%rsi,8), %rbx
    leaq    8(%r10,%rsi,8), %r10
    leaq    8(%r12,%rsi,8), %r12
    leaq    8(%r11,%rsi,8), %r11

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
    .section .note.GNU-stack,"",@progbits
