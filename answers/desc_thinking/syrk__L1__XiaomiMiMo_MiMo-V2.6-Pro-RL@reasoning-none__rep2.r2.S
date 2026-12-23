    .text
    .globl syrk
    .type syrk, @function

syrk:
    # Args: n=%rdi, m=%rsi, alpha=%xmm0, beta=%xmm1, C=%rdx, A=%rcx

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # n
    movq    %rsi, %r13      # m
    movq    %rdx, %r8       # C base
    movq    %rcx, %r9       # A base

    vbroadcastsd %xmm0, %ymm12   # alpha
    vbroadcastsd %xmm1, %ymm13   # beta

    xorq    %r14, %r14      # i = 0

.L_i_loop:
    cmpq    %r12, %r14
    jge     .L_exit

    movq    %r14, %rax
    imulq   %r13, %rax
    leaq    (%r9, %rax, 8), %r10     # &A[i][0]

    movq    %r14, %rax
    imulq   %r12, %rax
    leaq    (%r8, %rax, 8), %r15     # &C[i][0]

    xorq    %r11, %r11      # j = 0

.L_j_loop:
    cmpq    %r14, %r11
    jg      .L_i_next

    movq    %r14, %rax
    subq    %r11, %rax      # i - j
    cmpq    $3, %rax
    jl      .L_single_col

    # 4-column block
    movq    %r11, %rax
    imulq   %r13, %rax
    leaq    (%r9, %rax, 8), %rbx     # &A[j]

    movq    %r13, %rax
    shlq    $3, %rax
    leaq    (%rbx, %rax), %rcx       # &A[j+1]
    leaq    (%rcx, %rax), %rdi       # &A[j+2]
    leaq    (%rdi, %rax), %rbp       # &A[j+3]

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorq    %rsi, %rsi
    movq    %r13, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .L_4c_tail

.L_4c_vec:
    vmovupd (%r10, %rsi, 8), %ymm4
    vmovupd (%rbx, %rsi, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    vmovupd (%rcx, %rsi, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vmovupd (%rdi, %rsi, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd (%rbp, %rsi, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %rsi
    decq    %rax
    jnz     .L_4c_vec

.L_4c_tail:
    movq    %r13, %rax
    andq    $3, %rax
    jz      .L_4c_reduce

.L_4c_tail_loop:
    vmovsd  (%r10, %rsi, 8), %xmm4

    vmovsd  (%rbx, %rsi, 8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0

    vmovsd  (%rcx, %rsi, 8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

    vmovsd  (%rdi, %rsi, 8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmovsd  (%rbp, %rsi, 8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    incq    %rsi
    decq    %rax
    jnz     .L_4c_tail_loop

.L_4c_reduce:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpcklpd %xmm0, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1
    vunpcklpd %xmm1, %xmm1, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpcklpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpcklpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    leaq    (%r15, %r11, 8), %rax

    vmovsd  0(%rax), %xmm5
    vmulsd  %xmm13, %xmm5, %xmm5
    vmulsd  %xmm12, %xmm0, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, 0(%rax)

    vmovsd  8(%rax), %xmm5
    vmulsd  %xmm13, %xmm5, %xmm5
    vmulsd  %xmm12, %xmm1, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, 8(%rax)

    vmovsd  16(%rax), %xmm5
    vmulsd  %xmm13, %xmm5, %xmm5
    vmulsd  %xmm12, %xmm2, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, 16(%rax)

    vmovsd  24(%rax), %xmm5
    vmulsd  %xmm13, %xmm5, %xmm5
    vmulsd  %xmm12, %xmm3, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, 24(%rax)

    addq    $4, %r11
    jmp     .L_j_loop

.L_single_col:
    cmpq    %r14, %r11
    jg      .L_i_next

    movq    %r11, %rax
    imulq   %r13, %rax
    leaq    (%r9, %rax, 8), %rbx      # &A[j]

    vxorpd  %ymm0, %ymm0, %ymm0

    xorq    %rsi, %rsi
    movq    %r13, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .L_sc_tail

.L_sc_vec:
    vmovupd (%r10, %rsi, 8), %ymm4
    vmovupd (%rbx, %rsi, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    $4, %rsi
    decq    %rax
    jnz     .L_sc_vec

.L_sc_tail:
    movq    %r13, %rax
    andq    $3, %rax
    jz      .L_sc_reduce

.L_sc_tail_loop:
    vmovsd  (%r10, %rsi, 8), %xmm4
    vmovsd  (%rbx, %rsi, 8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    incq    %rsi
    decq    %rax
    jnz     .L_sc_tail_loop

.L_sc_reduce:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpcklpd %xmm0, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    leaq    (%r15, %r11, 8), %rsi
    vmovsd  (%rsi), %xmm5
    vmulsd  %xmm13, %xmm5, %xmm5
    vmulsd  %xmm12, %xmm0, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%rsi)

    incq    %r11
    jmp     .L_j_loop

.L_i_next:
    incq    %r14
    jmp     .L_i_loop

.L_exit:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
