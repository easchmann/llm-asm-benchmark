    .text
    .globl  mm3
    .type   mm3, @function

    # Compute one complete matrix product using the register setup
    # described below.  This macro is expanded separately for all three
    # products.
    #
    #   rdi = current left-matrix row
    #   rsi = current output row
    #   rdx = right-matrix base
    #   rcx = left-matrix row stride in bytes
    #   r12 = number of output rows
    #   r13 = output/right row length in bytes
    #   r14 = reduction length
    #   r15 = right-matrix row stride in bytes
    #   rbx = byte offset at which the scalar column tail begins
    .macro  MM3_PRODUCT
.Lmm3_row\@:
    xorl    %r8d, %r8d                  # output-column byte offset

.Lmm3_vector_test\@:
    cmpq    %rbx, %r8
    jae     .Lmm3_scalar_test\@

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rdi, %rax
    leaq    (%rdx,%r8), %r11
    movq    %r14, %r10

.Lmm3_vector_reduce\@:
    vbroadcastsd (%rax), %ymm1
    vmovupd (%r11), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $8, %rax
    addq    %r15, %r11
    decq    %r10
    jnz     .Lmm3_vector_reduce\@

    vmovupd %ymm0, (%rsi,%r8)
    addq    $32, %r8
    jmp     .Lmm3_vector_test\@

.Lmm3_scalar_test\@:
    cmpq    %r13, %r8
    jae     .Lmm3_row_done\@

    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rdi, %rax
    leaq    (%rdx,%r8), %r11
    movq    %r14, %r10

.Lmm3_scalar_reduce\@:
    vmovsd  (%rax), %xmm1
    vmulsd  (%r11), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rax
    addq    %r15, %r11
    decq    %r10
    jnz     .Lmm3_scalar_reduce\@

    vmovsd  %xmm0, (%rsi,%r8)
    addq    $8, %r8
    jmp     .Lmm3_scalar_test\@

.Lmm3_row_done\@:
    addq    %rcx, %rdi
    addq    %r13, %rsi
    decq    %r12
    jnz     .Lmm3_row\@
    .endm

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp

    # Preserve all incoming register arguments.
    movq    %rdi, -48(%rbp)             # ni
    movq    %rsi, -56(%rbp)             # nj
    movq    %rdx, -64(%rbp)             # nk
    movq    %rcx, -72(%rbp)             # nl
    movq    %r8,  -80(%rbp)             # nm
    movq    %r9,  -88(%rbp)             # E

    # E = A B: R = ni, N = nj, K = nk.
    movq    -48(%rbp), %r12
    movq    -56(%rbp), %r13
    shlq    $3, %r13
    movq    -64(%rbp), %r14
    movq    %r14, %rcx
    shlq    $3, %rcx
    movq    16(%rbp), %rdi              # A
    movq    24(%rbp), %rdx              # B
    movq    -88(%rbp), %rsi             # E
    movq    %r13, %r15
    movq    %r13, %rbx
    andq    $-32, %rbx
    MM3_PRODUCT

    # F = C D: R = nj, N = nl, K = nm.
    movq    -56(%rbp), %r12
    movq    -72(%rbp), %r13
    shlq    $3, %r13
    movq    -80(%rbp), %r14
    movq    %r14, %rcx
    shlq    $3, %rcx
    movq    40(%rbp), %rdi              # C
    movq    48(%rbp), %rdx              # D
    movq    32(%rbp), %rsi              # F
    movq    %r13, %r15
    movq    %r13, %rbx
    andq    $-32, %rbx
    MM3_PRODUCT

    # G = E F: R = ni, N = nl, K = nj.
    movq    -48(%rbp), %r12
    movq    -72(%rbp), %r13
    shlq    $3, %r13
    movq    -56(%rbp), %r14
    movq    %r14, %rcx
    shlq    $3, %rcx
    movq    -88(%rbp), %rdi             # E
    movq    32(%rbp), %rdx              # F
    movq    56(%rbp), %rsi              # G
    movq    %r13, %r15
    movq    %r13, %rbx
    andq    $-32, %rbx
    MM3_PRODUCT

    vzeroupper
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
