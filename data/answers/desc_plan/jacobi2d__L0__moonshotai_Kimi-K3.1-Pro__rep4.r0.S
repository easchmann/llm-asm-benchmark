    .section .rodata
    .p2align 3
.Lconstant_0_2:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13              # remaining time steps
    movq    %rdx, %rbx              # original A base
    movq    %rcx, %rbp              # original B base
    leaq    (,%rsi,8), %r12         # row stride = 8*n
    leaq    -2(%rsi), %r9           # m = n-2
    leaq    (,%r9,8), %r14          # L = 8*m
    movq    %r14, %r15
    andq    $-32, %r15              # V = L rounded down to 32 bytes
    movq    %r12, %r11
    negq    %r11                    # negative row stride

    vbroadcastsd .Lconstant_0_2(%rip), %ymm5

.Ltime_loop:
    # First pass: B = stencil(A).
    leaq    8(%rbx,%r12), %rsi      # &A[1*n + 1]
    leaq    8(%rbp,%r12), %rdi      # &B[1*n + 1]
    movq    %r9, %rcx               # interior rows remaining

.Lpass1_row:
    movq    %rsi, %rax
    movq    %rdi, %rdx
    leaq    (%rsi,%r15), %r8        # end of vector portion
    testq   %r15, %r15
    je      .Lpass1_scalar_setup

.Lpass1_vector:
    vmovupd (%rax), %ymm0           # center
    vmovupd -8(%rax), %ymm1         # left
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rax), %ymm1          # right
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rax,%r12), %ymm1      # lower row
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rax,%r11), %ymm1      # upper row
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)

    addq    $32, %rax
    addq    $32, %rdx
    cmpq    %r8, %rax
    jb      .Lpass1_vector

.Lpass1_scalar_setup:
    leaq    (%rsi,%r14), %r8        # end of complete interior row
    cmpq    %r8, %rax
    je      .Lpass1_row_done

.Lpass1_scalar:
    vmovsd  (%rax), %xmm0
    vmovsd  -8(%rax), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%rax), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rax,%r12), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rax,%r11), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)

    addq    $8, %rax
    addq    $8, %rdx
    cmpq    %r8, %rax
    jb      .Lpass1_scalar

.Lpass1_row_done:
    addq    %r12, %rsi
    addq    %r12, %rdi
    decq    %rcx
    jne     .Lpass1_row

    # Second pass: A = stencil(B).
    leaq    8(%rbp,%r12), %rsi      # &B[1*n + 1]
    leaq    8(%rbx,%r12), %rdi      # &A[1*n + 1]
    movq    %r9, %rcx

.Lpass2_row:
    movq    %rsi, %rax
    movq    %rdi, %rdx
    leaq    (%rsi,%r15), %r8
    testq   %r15, %r15
    je      .Lpass2_scalar_setup

.Lpass2_vector:
    vmovupd (%rax), %ymm0
    vmovupd -8(%rax), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rax), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rax,%r12), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rax,%r11), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)

    addq    $32, %rax
    addq    $32, %rdx
    cmpq    %r8, %rax
    jb      .Lpass2_vector

.Lpass2_scalar_setup:
    leaq    (%rsi,%r14), %r8
    cmpq    %r8, %rax
    je      .Lpass2_row_done

.Lpass2_scalar:
    vmovsd  (%rax), %xmm0
    vmovsd  -8(%rax), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%rax), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rax,%r12), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rax,%r11), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)

    addq    $8, %rax
    addq    $8, %rdx
    cmpq    %r8, %rax
    jb      .Lpass2_scalar

.Lpass2_row_done:
    addq    %r12, %rsi
    addq    %r12, %rdi
    decq    %rcx
    jne     .Lpass2_row

    decq    %r13
    jne     .Ltime_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
