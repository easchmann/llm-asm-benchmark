    .text
    .p2align 4
    .globl trmm
    .type trmm, @function
trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # broadcast alpha to all lanes of ymm15
    vbroadcastsd %xmm0, %ymm15

    xorl    %r8d, %r8d          # i = 0

.L_i_outer:
    cmpq    %r12, %r8
    jge     .L_done

    xorl    %r9d, %r9d          # j_block = 0

.L_j_block:
    movq    %r13, %rax
    subq    %r9, %rax
    cmpq    $4, %rax
    jl      .L_j_remainder

    # --- vectorized block: 4 doubles at a time ---
    vxorpd  %ymm0, %ymm0, %ymm0 # accum = 0

    leaq    1(%r8), %r10        # k = i+1

.L_k_loop_vec:
    cmpq    %r12, %r10
    jge     .L_k_done_vec

    # load A[k*m + i] and broadcast
    movq    %r12, %rax
    imulq   %r10, %rax
    addq    %r8, %rax
    shlq    $3, %rax
    vbroadcastsd (%r14,%rax), %ymm1

    # load B[k*n + j_block]
    movq    %r13, %rax
    imulq   %r10, %rax
    addq    %r9, %rax
    shlq    $3, %rax
    vmovupd (%r15,%rax), %ymm2

    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    incq    %r10
    jmp     .L_k_loop_vec

.L_k_done_vec:
    # B[i*n + j_block]
    movq    %r13, %rax
    imulq   %r8, %rax
    addq    %r9, %rax
    shlq    $3, %rax
    vmovupd (%r15,%rax), %ymm3
    vaddpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm3, (%r15,%rax)

    addq    $4, %r9
    jmp     .L_j_block

    # --- scalar remainder ---
.L_j_remainder:
    cmpq    %r13, %r9
    jge     .L_i_done

    vxorpd  %xmm0, %xmm0, %xmm0 # sum = 0
    leaq    1(%r8), %r10        # k = i+1

.L_k_loop_scalar:
    cmpq    %r12, %r10
    jge     .L_k_done_scalar

    # load A[k*m + i]
    movq    %r12, %rax
    imulq   %r10, %rax
    addq    %r8, %rax
    shlq    $3, %rax
    vmovsd  (%r14,%rax), %xmm1

    # load B[k*n + j]
    movq    %r13, %rax
    imulq   %r10, %rax
    addq    %r9, %rax
    shlq    $3, %rax
    vmovsd  (%r15,%rax), %xmm2

    vmulpd  %xmm1, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0

    incq    %r10
    jmp     .L_k_loop_scalar

.L_k_done_scalar:
    # B[i*n + j]
    movq    %r13, %rax
    imulq   %r8, %rax
    addq    %r9, %rax
    shlq    $3, %rax
    vmovsd  (%r15,%rax), %xmm3
    vaddpd  %xmm0, %xmm3, %xmm3
    vmulpd  %xmm15, %xmm3, %xmm3
    vmovsd  %xmm3, (%r15,%rax)

    incq    %r9
    jmp     .L_j_remainder

.L_i_done:
    incq    %r8
    jmp     .L_i_outer

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   trmm, .-trmm
