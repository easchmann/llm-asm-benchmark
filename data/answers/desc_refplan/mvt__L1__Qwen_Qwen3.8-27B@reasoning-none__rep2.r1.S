    .text
    .globl mvt
    .type mvt, @function
    .p2align 4

mvt:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    movq    %r8,  %rbx
    movq    %r9,  %r10
    xorl    %r11d, %r11d

.Lrow_loop:
    # row_ptr = A + i*n*8
    movq    %r11, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    addq    %r10, %rax

    vpxor   %ymm0, %ymm0, %ymm0

    movq    %r12, %rdi
    andq    $-4, %rdi
    testq   %rdi, %rdi
    jz      .Lscalar_start

    xorl    %esi, %esi

.Lvec_loop:
    movq    %rsi, %rcx
    shlq    $3, %rcx

    vmovupd (%rax, %rcx, 1), %ymm1
    vmovupd (%r15, %rcx, 1), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    vmovupd (%rbx, %rcx, 1), %ymm4
    vmovupd (%r14, %rcx, 1), %ymm5
    vmulpd  %ymm4, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm5, %ymm5
    vmovupd %ymm5, (%r14, %rcx, 1)

    addl    $4, %esi
    cmpq    %rdi, %rsi
    jb      .Lvec_loop

.Lscalar_start:
    # Reduce ymm0 to xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0
    movhps      %xmm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0

    # Save dot in xmm4 for scalar tail accumulation
    vmovsd  %xmm0, %xmm4

    # x1[i] += dot (will be updated after scalar tail if any)
    # For now, save i*8 offset
    movq    %r11, %rax
    shlq    $3, %rax

    # Scalar tail
    movq    %rdi, %rax        # j = vec_len
    cmpq    %r12, %rax
    je      .Lupdate_x1

.Lscalar_loop:
    # offset into A: (i*n + j)*8
    movq    %r11, %rdx
    imulq   %r12, %rdx
    addq    %rax, %rdx
    shlq    $3, %rdx

    movq    %rax, %rcx
    shlq    $3, %rcx

    vmovsd  (%r10, %rdx, 1), %xmm0
    vmovsd  (%r15, %rcx, 1), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0     # A[i][j]*y_1[j]
    vaddsd  %xmm0, %xmm4, %xmm4     # dot += ...

    vmovsd  (%rbx, %rcx, 1), %xmm2
    vmovsd  (%r14, %rcx, 1), %xmm3
    vmulsd  %xmm2, %xmm0, %xmm2     # A[i][j]*y_2[j]  (xmm0 = A[i][j]*y_1[j], wrong)
    # Need A[i][j] again. Let me reload.
    vmovsd  (%r10, %rdx, 1), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14, %rcx, 1)

    incq    %rax
    cmpq    %r12, %rax
    jb      .Lscalar_loop

.Lupdate_x1:
    movq    %r11, %rax
    shlq    $3, %rax
    vmovsd  (%r13, %rax, 1), %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13, %rax, 1)

.Lnext_row:
    incq    %r11
    cmpq    %r12, %r11
    jb      .Lrow_loop

    vzeroupper
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
