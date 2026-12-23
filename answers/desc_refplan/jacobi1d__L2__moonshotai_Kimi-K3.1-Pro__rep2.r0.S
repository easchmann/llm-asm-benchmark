    .section .rodata
    .p2align 3
.LC_three:
    .double 3.0

    .text
    .p2align 4
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # Each time step consists of two half-steps: A -> B, then B -> A.
    leaq    (%rdi,%rdi), %rdi       # rdi = 2 * tsteps

    leaq    -1(%rsi), %r9           # r9 = n - 1, exclusive scalar end
    leaq    -2(%rsi), %r8
    andq    $-4, %r8
    addq    $1, %r8                 # r8 = 1 + ((n - 2) & -4)

    vbroadcastsd .LC_three(%rip), %ymm2

.Lhalf_step:
    movl    $1, %eax                # i = 1

    cmpq    %r8, %rax
    jae     .Lscalar

.Lvector_loop:
    # Load src[i-1..i+2], src[i..i+3], and src[i+1..i+4].
    vmovupd -8(%rdx,%rax,8), %ymm0
    vmovupd (%rdx,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rdx,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)

    addq    $4, %rax
    cmpq    %r8, %rax
    jb      .Lvector_loop

.Lscalar:
    cmpq    %r9, %rax
    jae     .Lhalf_step_done

.Lscalar_loop:
    vmovsd  -8(%rdx,%rax,8), %xmm0
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)

    incq    %rax
    cmpq    %r9, %rax
    jb      .Lscalar_loop

.Lhalf_step_done:
    xchgq   %rdx, %rcx              # Swap source and destination.
    decq    %rdi
    jne     .Lhalf_step

    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
