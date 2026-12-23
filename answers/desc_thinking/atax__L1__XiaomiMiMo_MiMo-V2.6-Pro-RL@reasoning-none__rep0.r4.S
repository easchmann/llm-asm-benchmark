    .text
    .globl atax
    .type atax, @function
atax:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Args: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    movq    %rdx, %r14          // r14 = A
    movq    %rcx, %r15          // r15 = x
    movq    %rdi, %rbx          // rbx = m
    movq    %rsi, %r13          // r13 = n

    // 1. Zero out y (n doubles)
    xorq    %rax, %rax
    movq    %r13, %r10          // r10 = remaining count
    movq    %r8,  %r11          // r11 = pointer into y
    vpxor   %ymm0, %ymm0, %ymm0

.Lzero_loop:
    cmpq    $8, %r10
    jb      .Lzero_scalar
    vmovdqu %ymm0, (%r11)
    addq    $32, %r11
    subq    $8, %r10
    jnz     .Lzero_loop
    jmp     .Lzero_done

.Lzero_scalar:
    movsd   %xmm0, (%r11)
    addq    $8, %r11
    decq    %r10
    jnz     .Lzero_scalar

.Lzero_done:

    xorq    %r12, %r12          // r12 = i (row index)

.Lrow_loop:
    cmpq    %r12, %rbx
    je      .Ldone

    // r11 = A_row ptr = A + i*n*8
    movq    %r12, %rax
    imulq   %r13, %rax
    leaq    (%r14, %rax, 8), %r11

    // r10 = &tmp[i]
    leaq    (%r9, %r12, 8), %r10

    // 2. Compute tmp[i] = dot(A[i], x)
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rdi, %rdi          // j = 0

.Ldot_scal:
    cmpq    %rdi, %r13
    je      .Ldot_done

    vmovsd  (%r11, %rdi, 8), %xmm1
    vmulsd  (%r15, %rdi, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rdi
    jmp     .Ldot_scal

.Ldot_done:
    vmovsd  %xmm0, (%r10)

    // 3. y[j] += A[i][j] * tmp[i]
    vbroadcastsd %xmm0, %ymm2

    xorq    %rdi, %rdi          // j = 0

.Ly_update_vec:
    movq    %r13, %rax          // remaining = n - j
    subq    %rdi, %rax
    cmpq    $8, %rax
    jb      .Lly_update_scal

    vmovupd (%r11, %rdi, 8), %ymm1
    vmovupd (%r8,  %rdi, 8), %ymm3

    // y += A_row * tmp_i
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm3

    vmovupd %ymm3, (%r8, %rdi, 8)

    addq    $8, %rdi
    jmp     .Ly_update_vec

.Lly_update_scal:
    testq   %rax, %rax
    je      .Lnext_row

    vmovsd  (%r11, %rdi, 8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r8, %rdi, 8), %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8, %rdi, 8)

    incq    %rdi
    jmp     .Lly_update_scal

.Lnext_row:
    incq    %r12
    jmp     .Lrow_loop

.Ldone:
    xorl    %eax, %eax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size atax, .-atax
