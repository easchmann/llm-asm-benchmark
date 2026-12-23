    .section .rodata
    .p2align 3
.LC_0_2:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12

    # Each time step consists of two half-steps.
    addq    %rdi, %rdi
    vbroadcastsd .LC_0_2(%rip), %ymm15

.Lhalf_step:
    # Row pointers for interior row i = 1.
    movq    %rdx, %rbx                  # source row i-1
    leaq    (%rdx,%rsi,8), %r10         # source row i
    leaq    (%r10,%rsi,8), %r12         # source row i+1
    leaq    (%rcx,%rsi,8), %r11         # destination row i
    movl    $1, %r8d                    # i = 1

.Lrow:
    # Vector columns end at 1 + ((n - 2) & -4).
    movq    %rsi, %rax
    subq    $2, %rax
    andq    $-4, %rax
    addq    $1, %rax

    movl    $1, %r9d                    # j = 1
    cmpq    %rax, %r9
    jge     .Lscalar_setup

.Lvector_loop:
    vmovupd (%r10,%r9,8), %ymm0         # centre
    vmovupd -8(%r10,%r9,8), %ymm1       # left
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10,%r9,8), %ymm1        # right
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r12,%r9,8), %ymm1         # row i+1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rbx,%r9,8), %ymm1         # row i-1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)

    addq    $4, %r9
    cmpq    %rax, %r9
    jl      .Lvector_loop

.Lscalar_setup:
    # Scalar columns run while j < n-1.
    leaq    -1(%rsi), %rax
    cmpq    %rax, %r9
    jge     .Lrow_done

.Lscalar_loop:
    vmovsd  (%r10,%r9,8), %xmm0         # centre
    vmovsd  -8(%r10,%r9,8), %xmm1       # left
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%r10,%r9,8), %xmm1        # right
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r12,%r9,8), %xmm1         # row i+1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rbx,%r9,8), %xmm1         # row i-1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r9,8)

    incq    %r9
    cmpq    %rax, %r9
    jl      .Lscalar_loop

.Lrow_done:
    # Advance all rows by 8*n bytes. rax still holds n-1.
    leaq    (%r10,%rsi,8), %r10
    leaq    (%rbx,%rsi,8), %rbx
    leaq    (%r12,%rsi,8), %r12
    leaq    (%r11,%rsi,8), %r11

    incq    %r8
    cmpq    %rax, %r8
    jl      .Lrow

    # The destination becomes the source of the next half-step.
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .Lhalf_step

    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size jacobi2d, .-jacobi2d

    .section .note.GNU-stack,"",@progbits
