    .section .rodata
    .p2align 3
.Ljacobi2d_constant:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12

    # Each time step consists of two half-steps.
    addq    %rdi, %rdi
    vbroadcastsd .Ljacobi2d_constant(%rip), %ymm15

.Ljacobi2d_half_step:
    # rdx is the source matrix and rcx the destination matrix.
    # Set pointers for source row 1 and its neighbouring rows.
    movq    %rdx, %rbx                  # source row 0
    leaq    (%rdx,%rsi,8), %r10         # source row 1
    leaq    (%r10,%rsi,8), %r12         # source row 2
    leaq    (%rcx,%rsi,8), %r11         # destination row 1
    movq    $1, %r8                     # i = 1

.Ljacobi2d_row:
    # Vector columns end at 1 + ((n - 2) & -4).
    leaq    -2(%rsi), %rax
    andq    $-4, %rax
    incq    %rax
    movq    $1, %r9                     # j = 1

.Ljacobi2d_vector:
    cmpq    %rax, %r9
    jge     .Ljacobi2d_scalar

    vmovupd (%r10,%r9,8), %ymm0         # centre
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0 # + left
    vaddpd  8(%r10,%r9,8), %ymm0, %ymm0  # + right
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0   # + up
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0   # + down
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)

    addq    $4, %r9
    jmp     .Ljacobi2d_vector

.Ljacobi2d_scalar:
    # j + 1 < n is equivalent to j < n - 1.
    leaq    1(%r9), %rax
    cmpq    %rsi, %rax
    jge     .Ljacobi2d_row_done

    vmovsd  (%r10,%r9,8), %xmm0         # centre
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0 # + left
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0  # + right
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0   # + up
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0   # + down
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r9,8)

    incq    %r9
    jmp     .Ljacobi2d_scalar

.Ljacobi2d_row_done:
    # Advance all row pointers by 8*n bytes.
    leaq    (%r10,%rsi,8), %r10
    leaq    (%rbx,%rsi,8), %rbx
    leaq    (%r12,%rsi,8), %r12
    leaq    (%r11,%rsi,8), %r11

    incq    %r8
    # Continue while i + 1 < n, i.e. i < n - 1.
    leaq    1(%r8), %rax
    cmpq    %rsi, %rax
    jl      .Ljacobi2d_row

    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .Ljacobi2d_half_step

    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
