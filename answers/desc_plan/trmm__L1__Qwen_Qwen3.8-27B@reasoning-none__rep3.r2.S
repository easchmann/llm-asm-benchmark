    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    subq    $16, %rsp      # 8 bytes for alpha, 8 bytes padding/alignment

    # Save arguments
    movq    %rdi, %r8      # m
    movq    %rsi, %r9      # n
    movq    %rdx, %rbx     # A base
    movq    %rcx, %r12     # B base

    # Save alpha to stack
    movsd   %xmm0, -8(%rbp)   # alpha at -8(%rbp)

    # Outer loop: i = 0 .. m-1
    movq    $0, %r13       # i = 0

.L_outer_loop:
    cmpq    %r13, %r8
    jge     .L_done

    # j_block loop: j_block = 0, 8, 16, ...
    movq    $0, %r14       # j_block

.L_j_loop:
    cmpq    %r14, %r9
    jge     .L_next_i

    # remaining = n - j_block
    movq    %r9, %r15
    subq    %r14, %r15

    # If remaining >= 8, do vector block; else scalar tail
    cmpq    $8, %r15
    jl      .L_tail_block

    # ---- Vector path (8 doubles) ----
    vzeroupper

    # accumulator = 0
    vmovapd  %xmm0, %xmm0
    vinsertf128 %ymm0, %ymm0, %xmm0, 1

    # k from i+1 to m-1
    movq    %r13, %r11
    addq    $1, %r11        # k = i+1

.L_k_loop_vec:
    cmpq    %r8, %r11
    jge     .L_after_k_vec

    # A[k][i] address = rbx + (k*m + i)*8
    movq    %r11, %rax
    imulq   %r8, %rax
    addq    %r13, %rax
    shlq    $3, %rax
    addq    %rbx, %rax

    # Load scalar A[k][i] and broadcast to ymm
    movsd   (%rax), %xmm1
    vmovhlps %xmm1, %xmm1, %xmm1    # duplicate to upper 64 bits
    vinsertf128 %ymm1, %ymm1, %xmm1, 1

    # B[k][j_block..j_block+7] address = r12 + (k*n + j_block)*8
    movq    %r11, %rax
    imulq   %r9, %rax
    addq    %r14, %rax
    shlq    $3, %rax
    addq    %r12, %rax
    vmovupd %ymm2, (%rax)

    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm0

    addq    $1, %r11
    jmp     .L_k_loop_vec

.L_after_k_vec:
    # B[i][j_block..j_block+7]
    movq    %r13, %rax
    imulq   %r9, %rax
    addq    %r14, %rax
    shlq    $3, %rax
    addq    %r12, %rax
    vmovupd %ymm3, (%rax)

    vaddpd  %ymm3, %ymm0, %ymm3

    # multiply by alpha
    movsd   -8(%rbp), %xmm4
    vmovhlps %xmm4, %xmm4, %xmm4
    vinsertf128 %ymm4, %ymm4, %xmm4, 1
    vmulpd  %ymm4, %ymm3, %ymm3

    vmovupd (%rax), %ymm3

    addq    $8, %r14
    jmp     .L_j_loop

    # ---- Scalar tail path ----
.L_tail_block:
    # r15 = number of elements (1..7)
    xorl    %r11d, %r11d   # t = 0

.L_tail_t_loop:
    cmpq    %r15, %r11
    jge     .L_tail_done

    # acc = 0
    vzeroupper
    vxorpd  %xmm0, %xmm0, %xmm0

    # k from i+1 to m-1
    movq    %r13, %rax
    addq    $1, %rax

.L_tail_k_loop:
    cmpq    %r8, %rax
    jge     .L_tail_k_done

    # A[k][i]
    movq    %rax, %rcx
    imulq   %r8, %rcx
    addq    %r13, %rcx
    shlq    $3, %rcx
    addq    %rbx, %rcx
    movsd   (%rcx), %xmm1

    # B[k][j_block + t]
    movq    %rax, %rcx
    imulq   %r9, %rcx
    addq    %r14, %rcx
    addq    %r11, %rcx
    shlq    $3, %rcx
    addq    %r12, %rcx
    movsd   (%rcx), %xmm2

    vmulpd  %xmm1, %xmm2, %xmm2
    vaddpd  %xmm0, %xmm2, %xmm0

    addq    $1, %rax
    jmp     .L_tail_k_loop

.L_tail_k_done:
    # B[i][j_block + t]
    movq    %r13, %rax
    imulq   %r9, %rax
    addq    %r14, %rax
    addq    %r11, %rax
    shlq    $3, %rax
    addq    %r12, %rax

    movsd   (%rax), %xmm1
    vaddpd  %xmm1, %xmm0, %xmm1

    movsd   -8(%rbp), %xmm2
    vmulpd  %xmm2, %xmm1, %xmm1

    movsd   %xmm1, (%rax)

    addq    $1, %r11
    jmp     .L_tail_t_loop

.L_tail_done:
    addq    %r15, %r14
    jmp     .L_j_loop

.L_next_i:
    addq    $1, %r13
    jmp     .L_outer_loop

.L_done:
    addq    $16, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size trmm, .-trmm
