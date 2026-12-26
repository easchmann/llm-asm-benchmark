    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    # Optional empty-work checks.
    testq   %rdi, %rdi
    jle     .Learly_return
    cmpq    $3, %rsi
    jl      .Learly_return

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Preserve the arguments that will be needed throughout the sweeps.
    movq    %rdi, %r15              # time steps remaining
    movq    %rdx, %r14              # original A
    movq    %rcx, %r13              # original B

    leaq    -2(%rsi), %r10          # m = n - 2
    leaq    0(,%rsi,8), %rbx        # Sj = 8*n
    movq    %rsi, %rbp
    imulq   %rsi, %rbp
    shlq    $3, %rbp                # Si = 8*n*n

    # V = 32 * floor(m/4), the number of bytes handled by vectors per row.
    movq    %r10, %r11
    shrq    $2, %r11
    shlq    $5, %r11

    vbroadcastsd .LC125(%rip), %ymm7

    movq    %r14, %r8               # initial source: A
    movq    %r13, %r9               # initial destination: B

.Lsweep:
    movq    $1, %rax                # i = 1
.Li_loop:
    movq    $1, %rcx                # j = 1
.Lj_loop:
    # Form i*Si + j*Sj + 8, selecting element (i,j,1).
    movq    %rax, %rdx
    imulq   %rbp, %rdx
    movq    %rcx, %r12
    imulq   %rbx, %r12
    addq    %r12, %rdx
    addq    $8, %rdx

    leaq    (%r8,%rdx), %rsi        # p = source center
    leaq    (%r9,%rdx), %rdi        # q = destination center

    leaq    (%rsi,%r11), %rdx       # vector-loop end pointer
.Lvector_test:
    cmpq    %rdx, %rsi
    je      .Lscalar_setup

    vmovupd (%rsi), %ymm0           # center
    vaddpd  %ymm0, %ymm0, %ymm1     # 2*center

    # i contribution.
    vmovupd (%rsi,%rbp), %ymm2
    movq    %rsi, %r12
    subq    %rbp, %r12
    vmovupd (%r12), %ymm3
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm7, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # j contribution.
    vmovupd (%rsi,%rbx), %ymm2
    movq    %rsi, %r12
    subq    %rbx, %r12
    vmovupd (%r12), %ymm3
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm7, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # k contribution.
    vmovupd 8(%rsi), %ymm2
    vmovupd -8(%rsi), %ymm3
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm7, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovupd %ymm0, (%rdi)

    addq    $32, %rsi
    addq    $32, %rdi
    jmp     .Lvector_test

.Lscalar_setup:
    # End pointer for the zero-to-three-element scalar tail.
    movq    %r10, %rdx
    shlq    $3, %rdx                # 8*m
    subq    %r11, %rdx              # 8*m - V
    addq    %rsi, %rdx

.Lscalar_test:
    cmpq    %rdx, %rsi
    je      .Lrow_done

    vmovsd  (%rsi), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1

    # i contribution.
    vmovsd  (%rsi,%rbp), %xmm2
    movq    %rsi, %r12
    subq    %rbp, %r12
    vmovsd  (%r12), %xmm3
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm7, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    # j contribution.
    vmovsd  (%rsi,%rbx), %xmm2
    movq    %rsi, %r12
    subq    %rbx, %r12
    vmovsd  (%r12), %xmm3
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm7, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    # k contribution.
    vmovsd  8(%rsi), %xmm2
    vmovsd  -8(%rsi), %xmm3
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm7, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    vmovsd  %xmm0, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    jmp     .Lscalar_test

.Lrow_done:
    incq    %rcx
    cmpq    %r10, %rcx
    jle     .Lj_loop

    incq    %rax
    cmpq    %r10, %rax
    jle     .Li_loop

    # After A -> B, immediately perform B -> A.  After B -> A,
    # one complete time step has finished.
    cmpq    %r14, %r8
    jne     .Lfull_step_done

    movq    %r13, %r8
    movq    %r14, %r9
    jmp     .Lsweep

.Lfull_step_done:
    decq    %r15
    jz      .Ldone

    movq    %r14, %r8
    movq    %r13, %r9
    jmp     .Lsweep

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Learly_return:
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .p2align 3
.LC125:
    .quad   0x3fc0000000000000      # 0.125

    .section .note.GNU-stack,"",@progbits
