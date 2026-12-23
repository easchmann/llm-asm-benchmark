    .section .rodata
    .p2align 3
.Ljacobi2d_point_two:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12

    # ymm15 = 0.2 in every double-precision lane.
    vbroadcastsd .Ljacobi2d_point_two(%rip), %ymm15

    # Each time step consists of two half-steps: A -> B, then B -> A.
    addq    %rdi, %rdi

    # Vector starts are j = 1, 5, ... while j < rax, where
    # rax = 1 + ((n - 2) & -4).
    movq    %rsi, %rax
    subq    $2, %rax
    andq    $-4, %rax
    addq    $1, %rax

.Lhalf_step:
    # Set pointers for source row 1 and its two neighboring rows,
    # and for destination row 1.
    leaq    (%rdx,%rsi,8), %r10       # source row i
    movq    %rdx, %rbx                # source row i-1
    leaq    (%r10,%rsi,8), %r12       # source row i+1
    leaq    (%rcx,%rsi,8), %r11       # destination row i

    # There are n-2 interior rows; n >= 3, so this count is nonzero.
    leaq    -2(%rsi), %r8

.Lrow_loop:
    movq    $1, %r9                   # j = 1

.Lvector_loop:
    cmpq    %rax, %r9
    jge     .Lscalar_prepare

    # Four adjacent elements, summed in source-expression order:
    # centre, left, right, row i+1, row i-1.
    vmovupd (%r10,%r9,8), %ymm0
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0
    vaddpd  8(%r10,%r9,8), %ymm0, %ymm0
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)

    addq    $4, %r9
    jmp     .Lvector_loop

.Lscalar_prepare:
    # Use k = j+1 in the scalar loop. Then k < n is equivalent to
    # j < n-1, and element j is at displacement -8 with index k.
    incq    %r9

.Lscalar_loop:
    cmpq    %rsi, %r9
    jge     .Lrow_done

    vmovsd  -8(%r10,%r9,8), %xmm0     # centre
    vaddsd  -16(%r10,%r9,8), %xmm0, %xmm0  # left
    vaddsd  (%r10,%r9,8), %xmm0, %xmm0     # right
    vaddsd  -8(%r12,%r9,8), %xmm0, %xmm0   # row i+1
    vaddsd  -8(%rbx,%r9,8), %xmm0, %xmm0   # row i-1
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, -8(%r11,%r9,8)

    incq    %r9
    jmp     .Lscalar_loop

.Lrow_done:
    # Advance all four row pointers by 8*n bytes.
    movq    %rsi, %r9
    shlq    $3, %r9
    addq    %r9, %r10
    addq    %r9, %rbx
    addq    %r9, %r12
    addq    %r9, %r11

    decq    %r8
    jnz     .Lrow_loop

    # Exchange source and destination for the next half-step.
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .Lhalf_step

    vzeroupper
    popq    %r12
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
