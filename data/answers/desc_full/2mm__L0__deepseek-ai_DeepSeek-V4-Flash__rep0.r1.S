    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # Save arguments
    movq    %rdi, 0(%rsp)      # ni
    movq    %rsi, 8(%rsp)      # nj
    movq    %rdx, 16(%rsp)     # nk
    movq    %rcx, 24(%rsp)     # nl
    movsd   %xmm0, 32(%rsp)    # alpha
    movsd   %xmm1, 40(%rsp)    # beta
    movq    16(%rbp), %r12     # tmp
    movq    24(%rbp), %r13     # A
    movq    32(%rbp), %r14     # B
    movq    40(%rbp), %r15     # C
    movq    48(%rbp), %rbx     # D

    # Step 1: tmp = alpha * A * B
    movq    0(%rsp), %r8       # ni
    movq    8(%rsp), %r9       # nj
    movq    16(%rsp), %r10     # nk

    xorq    %rsi, %rsi         # i = 0
.L1_loop_i:
    cmpq    %r8, %rsi
    jge     .L1_done_i
    xorq    %rdi, %rdi         # j = 0
.L1_loop_j:
    cmpq    %r9, %rdi
    jge     .L1_done_j

    # tmp[i*nj + j] = 0
    movq    %rsi, %rax
    imulq   %r9, %rax
    addq    %rdi, %rax
    leaq    (%r12,%rax,8), %rcx
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)

    # Inner k loop - scalar (safe for all sizes)
    xorq    %rdx, %rdx         # k = 0
.L1_loop_k:
    cmpq    %r10, %rdx
    jge     .L1_done_k

    # Load alpha
    movsd   32(%rsp), %xmm1

    # A[i*nk + k]
    movq    %rsi, %rax
    imulq   %r10, %rax
    addq    %rdx, %rax
    movsd   (%r13,%rax,8), %xmm2

    # B[k*nj + j]
    movq    %rdx, %rax
    imulq   %r9, %rax
    addq    %rdi, %rax
    movsd   (%r14,%rax,8), %xmm3

    mulsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    addsd   (%rcx), %xmm3
    movsd   %xmm3, (%rcx)

    incq    %rdx
    jmp     .L1_loop_k
.L1_done_k:
    incq    %rdi
    jmp     .L1_loop_j
.L1_done_j:
    incq    %rsi
    jmp     .L1_loop_i
.L1_done_i:

    # Step 2: D = beta * D + tmp * C
    movq    0(%rsp), %r8       # ni
    movq    24(%rsp), %r9      # nl
    movq    8(%rsp), %r10      # nj (for k loop)

    xorq    %rsi, %rsi         # i = 0
.L2_loop_i:
    cmpq    %r8, %rsi
    jge     .L2_done_i
    xorq    %rdi, %rdi         # j = 0
.L2_loop_j:
    cmpq    %r9, %rdi
    jge     .L2_done_j

    # D[i*nl + j] *= beta
    movq    %rsi, %rax
    imulq   %r9, %rax
    addq    %rdi, %rax
    leaq    (%rbx,%rax,8), %r11  # D_ptr

    movsd   40(%rsp), %xmm1      # beta
    movsd   (%r11), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11)

    # Inner k loop - scalar
    xorq    %rdx, %rdx         # k = 0
.L2_loop_k:
    cmpq    %r10, %rdx
    jge     .L2_done_k

    # tmp[i*nj + k]
    movq    %rsi, %rax
    imulq   %r10, %rax
    addq    %rdx, %rax
    movsd   (%r12,%rax,8), %xmm2

    # C[k*nl + j]
    movq    %rdx, %rax
    imulq   %r9, %rax
    addq    %rdi, %rax
    movsd   (%r15,%rax,8), %xmm3

    mulsd   %xmm2, %xmm3
    addsd   (%r11), %xmm3
    movsd   %xmm3, (%r11)

    incq    %rdx
    jmp     .L2_loop_k
.L2_done_k:
    incq    %rdi
    jmp     .L2_loop_j
.L2_done_j:
    incq    %rsi
    jmp     .L2_loop_i
.L2_done_i:

    # Epilogue
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm2, .-mm2
