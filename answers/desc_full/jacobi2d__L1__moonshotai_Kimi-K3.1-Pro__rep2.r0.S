    .section .rodata
    .p2align 3
.Ljacobi2d_constant:
    .double 0.2

    .text
    .p2align 4
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %r12

    # r9 = row stride in bytes.
    movq    %rsi, %r9
    shlq    $3, %r9

    vbroadcastsd .Ljacobi2d_constant(%rip), %ymm5

.Ltime_loop:
    # Each time step consists of A -> B followed by B -> A.
    movl    $2, %r12d

.Lpass_loop:
    # r10/r11 point to (i-1, 1) in the source/destination.
    # Thus (%r10,%r9) is the center, (%r10) is above, and
    # (%r10,%r9,2) is below.
    leaq    8(%rdx), %r10
    leaq    8(%rcx), %r11

    movq    %rsi, %r8
    subq    $2, %r8                  # Number of interior rows.

.Lrow_loop:
    movq    %rsi, %rax
    subq    $2, %rax                 # Interior columns remaining.
    cmpq    $4, %rax
    jb      .Lscalar_setup

.Lvector_loop:
    vmovupd (%r10,%r9), %ymm0         # Center.
    vaddpd  -8(%r10,%r9), %ymm0, %ymm0
    vaddpd  8(%r10,%r9), %ymm0, %ymm0
    vaddpd  (%r10,%r9,2), %ymm0, %ymm0
    vaddpd  (%r10), %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9)

    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Lvector_loop

.Lscalar_setup:
    testq   %rax, %rax
    je      .Lrow_done

.Lscalar_loop:
    vmovsd  (%r10,%r9), %xmm0
    vaddsd  -8(%r10,%r9), %xmm0, %xmm0
    vaddsd  8(%r10,%r9), %xmm0, %xmm0
    vaddsd  (%r10,%r9,2), %xmm0, %xmm0
    vaddsd  (%r10), %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r9)

    addq    $8, %r10
    addq    $8, %r11
    decq    %rax
    jne     .Lscalar_loop

.Lrow_done:
    # Skip the last column of this row and column zero of the next.
    addq    $16, %r10
    addq    $16, %r11
    decq    %r8
    jne     .Lrow_loop

    # Swap source and destination for the next pass.
    xchgq   %rdx, %rcx
    decl    %r12d
    jne     .Lpass_loop

    decq    %rdi
    jne     .Ltime_loop

    vzeroupper
    popq    %r12
    ret

    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
