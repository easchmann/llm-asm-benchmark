    .section .rodata
    .p2align 3
.LC_three:
    .double 3.0

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # Each original time step consists of two half-steps: A -> B, B -> A.
    addq    %rdi, %rdi              # rdi = 2 * tsteps

    # r8 = 1 + ((n - 2) & -4): exclusive bound for the vector loop.
    leaq    -2(%rsi), %r8
    andq    $-4, %r8
    incq    %r8

    leaq    -1(%rsi), %r9           # exclusive end of the interior: n - 1
    vbroadcastsd .LC_three(%rip), %ymm2

.Lhalf_step:
    movl    $1, %eax                # i = 1

.Lvector_loop:
    cmpq    %r8, %rax
    jge     .Lscalar_loop

    # Form ((src[i-1] + src[i]) + src[i+1]) / 3 in four lanes.
    vmovupd -8(%rdx,%rax,8), %ymm0
    vmovupd  (%rdx,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rdx,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lvector_loop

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
    xchgq   %rdx, %rcx              # swap source and destination
    decq    %rdi
    jne     .Lhalf_step

    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
