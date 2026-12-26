    .text
    .globl syrk
    .type syrk, @function

syrk:
    # Args: n=%rdi, m=%rsi, alpha=%xmm0, beta=%xmm1, C=%rdx, A=%rcx
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12        # n
    movq    %rsi, %r13        # m
    movq    %rdx, %r8         # C base
    movq    %rcx, %r9         # A base

    # Keep scalar alpha/beta for scalar tail/reduce (xmm12, xmm13)
    vmovsd  %xmm0, %xmm12, %xmm12
    vmovsd  %xmm1, %xmm13, %xmm13

    # Broadcast for vector use if needed (optional; we use scalar here)
    vbroadcastsd %xmm0, %ymm14   # alpha broadcast
    vbroadcastsd %xmm1, %ymm15   # beta broadcast

    xorq    %r14, %r14        # i = 0

.L_i_loop:
    cmpq    %r12, %r14
    jge     .L_exit

    # &C[i][0]
    movq    %r14, %rax
    imulq   %r12, %rax
    leaq    (%r8, %rax, 8), %r10

    # &A[i][0]
    movq    %r14, %rax
    imulq   %r13, %rax
    leaq    (%r9, %rax, 8), %r11

    xorq    %rbx, %rbx        # j = 0

.L_j_loop:
    cmpq    %r14, %rbx
    jg      .L_i_next

    # &A[j][0]
    movq    %rbx, %rax
    imulq   %r13, %rax
    leaq    (%r9, %rax, 8), %r15

    # sum = 0
    vxorpd  %ymm0, %ymm0, %ymm0

    # k counter in %rdx (caller-saved, free)
    xorq    %rdx, %rdx

    movq    %r13, %rax
    shrq    $2, %rax          # number of 4-iterations
    testq   %rax, %rax
    jz      .L_tail_check

.L_vec:
    vmovupd (%r11, %rdx, 8), %ymm4
    vmovupd (%r15, %rdx, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    $4, %rdx
    decq    %rax
    jnz     .L_vec

.L_tail_check:
    movq    %r13, %rax
    andq    $3, %rax
    jz      .L_reduce

.L_tail:
    vmovsd  (%r11, %rdx, 8), %xmm4
    vmovsd  (%r15, %rdx, 8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    incq    %rdx
    decq    %rax
    jnz     .L_tail

.L_reduce:
    # horizontal sum of ymm0 -> xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0        # xmm0 = [a+b, c+d]
    vpermilpd $1, %xmm0, %xmm1         # xmm1 = [c+d, a+b]
    vaddsd  %xmm1, %xmm0, %xmm0        # xmm0[0] = a+b+c+d

    # C[i][j] = beta*C[i][j] + alpha*sum
    leaq    (%r10, %rbx, 8), %rax
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm13, %xmm2, %xmm2        # beta * C[i][j]
    vmulsd  %xmm12, %xmm0, %xmm3        # alpha * sum
    vaddsd  %xmm2, %xmm3, %xmm2
    vmovsd  %xmm2, (%rax)

    incq    %rbx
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
    popq    %rbx
    ret

.size syrk, .-syrk
