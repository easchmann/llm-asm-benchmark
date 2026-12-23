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

    movq    %rdi, %r8
    movq    %rsi, %r13
    movq    %rdx, %r12
    movq    %rcx, %r14

    movq    %r13, %rax
    salq    $3, %rax
    movq    %rax, %r15

    leaq    -2(%r13), %r9

.Louter:
    movq    $1, %rbx
.Lpass1_i:
    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%r12, %rax), %rdx
    leaq    (%r14, %rax), %rcx

    movq    %rdx, %r10
    subq    %r15, %r10
    movq    %rdx, %r11
    addq    %r15, %r11

    movq    %r9, %rax
    shrq    $3, %rax
    movq    %rax, %r10            # r10 = num_vec_iters (clobbering up row, save separately)
    movq    %r9, %rax
    andq    $7, %rax
    movq    %rax, %r11            # r11 = remainder

    # Save up and down row pointers
    # I need them again. Let me store them on stack or use different regs.
    # Actually, I can recompute them. Or I can use %rbx for one and keep the other.
    
    # Let me just recompute up/down in each iteration of the vector loop. It's a minor cost.
    
    movq    $1, %rbp
    testq   %r10, %r10
    jz      .Lpass1_scalar

.Lpass1_vec:
    movq    %rbp, %rax
    salq    $3, %rax

    vmovapd (%rdx, %rax, 1), %ymm0
    vmovapd -8(%rdx, %rax, 1), %ymm1
    vmovapd 8(%rdx, %rax, 1), %ymm2

    # Recompute up/down rows
    movq    %rdx, %r12
    subq    %r15, %r12
    vmovapd (%r12, %rax, 1), %ymm3
    movq    %rdx, %r12
    addq    %r15, %r12
    vmovapd (%r12, %rax, 1), %ymm4

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  .LC0(%rip), %ymm0, %ymm0
    vmovapd %ymm0, (%rcx, %rax, 1)

    addq    $8, %rbp
    decq    %r10
    jnz     .Lpass1_vec

.Lpass1_scalar:
    # r11 = remainder, rbp = current column
    testq   %r11, %r11
    jz      .Lpass1_i_done

.Lpass1_scalar_loop:
    movq    %rbp, %rax
    salq    $3, %rax

    movsd   (%rdx, %rax, 1), %xmm0
    movsd   -8(%rdx, %rax, 1), %xmm1
    movsd   8(%rdx, %rax, 1), %xmm2

    movq    %rdx, %r12
    subq    %r15, %r12
    movsd   (%r12, %rax, 1), %xmm3
    movq    %rdx, %r12
    addq    %r15, %r12
    movsd   (%r12, %rax, 1), %xmm4

    addsd   %xmm1, %xmm0, %xmm0
    addsd   %xmm2, %xmm0, %xmm0
    addsd   %xmm3, %xmm0, %xmm0
    addsd   %xmm4, %xmm0, %xmm0
    mulsd   .LC0(%rip), %xmm0, %xmm0
    movsd   %xmm0, (%rcx, %rax, 1)

    addq    $1, %rbp
    decq    %r11
    jnz     .Lpass1_scalar_loop

.Lpass1_i_done:
    addq    $1, %rbx
    leaq    -2(%r13), %rax
    cmpq    %rbx, %rax
    jle     .Lpass1_i

    # === Pass 2: B -> A ===
    movq    $1, %rbp
.Lpass2_i:
    movq    %rbp, %rax
    imulq   %r15, %rax
    leaq    (%r14, %rax), %rdx
    leaq    (%r12, %rax), %rcx

    movq    %r9, %rax
    shrq    $3, %rax
    movq    %rax, %r10
    movq    %r9, %rax
    andq    $7, %rax
    movq    %rax, %r11

    movq    $1, %rbx
    testq   %r10, %r10
    jz      .Lpass2_scalar

.Lpass2_vec:
    movq    %rbx, %rax
    salq    $3, %rax

    vmovapd (%rdx, %rax, 1), %ymm0
    vmovapd -8(%rdx, %rax, 1), %ymm1
    vmovapd 8(%rdx, %rax, 1), %ymm2

    movq    %rdx, %r12
    subq    %r15, %r12
    vmovapd (%r12, %rax, 1), %ymm3
    movq    %rdx, %r12
    addq    %r15, %r12
    vmovapd (%r12, %rax, 1), %ymm4

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  .LC0(%rip), %ymm0, %ymm0
    vmovapd %ymm0, (%rcx, %rax, 1)

    addq    $8, %rbx
    decq    %r10
    jnz     .Lpass2_vec

.Lpass2_scalar:
    testq   %r11, %r11
    jz      .Lpass2_i_done

.Lpass2_scalar_loop:
    movq    %rbx, %rax
    salq    $3, %rax

    movsd   (%rdx, %rax, 1), %xmm0
    movsd   -8(%rdx, %rax, 1), %xmm1
    movsd   8(%rdx, %rax, 1), %xmm2

    movq    %rdx, %r12
    subq    %r15, %r12
    movsd   (%r12, %rax, 1), %xmm3
    movq    %rdx, %r12
    addq    %r15, %r12
    movsd   (%r12, %rax, 1), %xmm4

    addsd   %xmm1, %xmm0, %xmm0
    addsd   %xmm2, %xmm0, %xmm0
    addsd   %xmm3, %xmm0, %xmm0
    addsd   %xmm4, %xmm0, %xmm0
    mulsd   .LC0(%rip), %xmm0, %xmm0
    movsd   %xmm0, (%rcx, %rax, 1)

    addq    $1, %rbx
    decq    %r11
    jnz     .Lpass2_scalar_loop

.Lpass2_i_done:
    addq    $1, %rbp
    leaq    -2(%r13), %rax
    cmpq    %rbp, %rax
    jle     .Lpass2_i

    decq    %r8
    jnz     .Louter

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
.LC0:
    .double 0.2
