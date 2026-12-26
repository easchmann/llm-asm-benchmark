    .section .rodata
    .p2align 3
.LC_three:
    .double 3.0

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # ymm2/xmm2 contains 3.0 in every lane.
    vbroadcastsd .LC_three(%rip), %ymm2

    # r8 = 1 + ((n - 2) & -4): end of the four-element vector part.
    leaq    -2(%rsi), %r8
    andq    $-4, %r8
    leaq    1(%r8), %r8

    # r9 = n - 1: one past the last interior element.
    leaq    -1(%rsi), %r9

    # Each time step consists of two half-steps.
    addq    %rdi, %rdi

    .p2align 4
.Lhalf_step:
    movq    $1, %rax

    .p2align 4
.Lvector_loop:
    cmpq    %r8, %rax
    jge     .Lscalar_loop

    vmovupd -8(%rdx,%rax,8), %ymm0
    vmovupd  (%rdx,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rdx,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lvector_loop

    .p2align 4
.Lscalar_loop:
    cmpq    %r9, %rax
    jge     .Lhalf_step_done

    vmovsd  -8(%rdx,%rax,8), %xmm0
    vaddsd   (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)

    incq    %rax
    jmp     .Lscalar_loop

.Lhalf_step_done:
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .Lhalf_step

    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
