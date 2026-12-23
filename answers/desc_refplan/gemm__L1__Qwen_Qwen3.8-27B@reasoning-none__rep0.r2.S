    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbx

    # rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B
    # xmm0 = alpha, xmm1 = beta

    # rbx = nj & -4 (number of elements in vector part)
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # Broadcast beta to ymm5
    movsd   %xmm1, %xmm5
    unpcklpd %xmm5, %xmm5
    movapd  %xmm5, %ymm5
    vinsertf128 $1, %xmm5, %ymm5, %ymm5

.row_loop:
    testq   %rdi, %rdi
    je      .row_done

    # r11 = start of current C row
    movq    %rcx, %r11

    # Scale row by beta
    leaq    (%r11,%rbx,8), %r14
    cmpq    %r11, %r14
    je      .scale_scalar

.scale_vec:
    vmulpd  %ymm5, (%r11), %ymm2
    vmovapd %ymm2, (%r11)
    addq    $32, %r11
    cmpq    %r14, %r11
    jl      .scale_vec

.scale_scalar:
    movq    %rbx, %rax
    movq    %rsi, %r14
    subq    %rax, %r14
    testq   %r14, %r14
    je      .k_loop_start

.scale_scalar_loop:
    vmulsd  %xmm1, (%r11), %xmm2
    vmovsd  %xmm2, (%r11)
    addq    $8, %r11
    subq    $1, %r14
    testq   %r14, %r14
    jne     .scale_scalar_loop

.k_loop_start:
    movq    %rcx, %r11
    movq    %rdx, %r14

    testq   %r14, %r14
    je      .advance_rows

.k_loop:
    # s = alpha * A[i][k]
    movq    %r14, %rax
    shlq    $3, %rax
    leaq    (%r8,%rax), %rax
    vmulsd  %xmm0, (%rax), %xmm2

    # Broadcast s to ymm3
    movsd   %xmm2, %xmm3
    unpcklpd %xmm3, %xmm3
    movapd  %xmm3, %ymm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3

    # B row pointer
    movq    %r14, %rax
    imulq   %rsi, %rax
    leaq    (%r9,%rax,8), %r15

    # Vector part
    leaq    (%r11,%rbx,8), %r13
    cmpq    %r11, %r13
    je      .inner_scalar

.inner_vec:
    vmulpd  %ymm3, (%r15), %ymm4
    vaddpd  %ymm4, (%r11), %ymm4
    vmovapd %ymm4, (%r11)
    addq    $32, %r11
    addq    $32, %r15
    cmpq    %r13, %r11
    jl      .inner_vec

.inner_scalar:
    movq    %rbx, %rax
    movq    %rsi, %r13
    subq    %rax, %r13
    testq   %r13, %r13
    je      .k_loop_end

.inner_scalar_loop:
    vmulsd  %xmm2, (%r15), %xmm4
    vaddsd  %xmm4, (%r11), %xmm4
    vmovsd  %xmm4, (%r11)
    addq    $8, %r11
    addq    $8, %r15
    subq    $1, %r13
    testq   %r13, %r13
    jne     .inner_scalar_loop

.k_loop_end:
    addq    $1, %r14
    cmpq    %rdx, %r14
    jl      .k_loop

.advance_rows:
    leaq    (%rcx,%rsi,8), %rcx
    leaq    (%r8,%rdx,8), %r8
    subq    $1, %rdi
    jmp     .row_loop

.row_done:
    vzeroupper
    popq    %rbx
    ret
