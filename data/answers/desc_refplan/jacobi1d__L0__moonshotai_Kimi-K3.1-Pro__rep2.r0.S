    .section .rodata
    .p2align 3
.LC3:
    .double 3.0

    .text
    .globl jacobi1d
    .type jacobi1d, @function
    .p2align 4
jacobi1d:
    # Each time step consists of two half-steps: A -> B, then B -> A.
    addq    %rdi, %rdi              # rdi = 2 * tsteps

    # r8 = 1 + floor((n - 2) / 4) * 4, the first scalar index.
    leaq    -2(%rsi), %r8
    andq    $-4, %r8
    incq    %r8
    leaq    -1(%rsi), %r9           # r9 = n - 1

    vbroadcastsd .LC3(%rip), %ymm2

.Lhalf_step:
    movl    $1, %eax                # i = 1

.Lvector_loop:
    cmpq    %r8, %rax
    jge     .Lscalar_loop

    vmovupd -8(%rdx,%rax,8), %ymm0  # src[i-1 .. i+2]
    vmovupd  (%rdx,%rax,8), %ymm1   # src[i   .. i+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rdx,%rax,8), %ymm1   # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)    # dst[i .. i+3]

    addq    $4, %rax
    jmp     .Lvector_loop

.Lscalar_loop:
    cmpq    %r9, %rax
    jge     .Lhalf_step_done

    vmovsd  -8(%rdx,%rax,8), %xmm0
    vmovsd   (%rdx,%rax,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%rdx,%rax,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)

    incq    %rax
    jmp     .Lscalar_loop

.Lhalf_step_done:
    xchgq   %rdx, %rcx              # Swap source and destination.
    decq    %rdi
    jnz     .Lhalf_step

    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
