    .text
    .globl mm2

mm2:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r15          # nl

    vmovapd %xmm0, %xmm12       # alpha
    vmovapd %xmm1, %xmm13       # beta

    movq    %r8,  %r10          # tmp
    movq    %r9,  %r11          # A

    # Load B, C, D from stack
    movq    8(%rsp), %r8        # B
    movq    16(%rsp), %r9       # C
    movq    24(%rsp), %rbx      # D

    # ---------------------------------------------
    # Phase 1: tmp = alpha * A * B
    #   i loop
    xorq    %rax, %rax          # i = 0
.L1_i_loop:
    cmpq    %r12, %rax
    jge     .L1_done_i

    # j loop
    xorq    %rcx, %rcx          # j = 0
.L1_j_loop:
    cmpq    %r13, %rcx
    jge     .L1_next_i

    # accumulator scalar
    vxorpd  %xmm0, %xmm0, %xmm0

    # k loop
    xorq    %rdx, %rdx          # k = 0
.L1_k_loop:
    cmpq    %r14, %rdx
    jge     .L1_k_done

    # address A[i][k] = A + (i*nk + k)*8
    movq    %rax, %rsi
    imulq   %r14, %rsi
    addq    %rdx, %rsi
    shlq    $3, %rsi
    addq    %r11, %rsi          # now rsi = &A[i][k]

    # address B[k][j] = B + (k*nj + j)*8
    movq    %rdx, %rdi
    imulq   %r13, %rdi
    addq    %rcx, %rdi
    shlq    $3, %rdi
    addq    %r8, %rdi           # now rdi = &B[k][j]

    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rdx
    jmp     .L1_k_loop

.L1_k_done:
    # tmp[i*nj + j] = alpha * accumulator
    vmovapd %xmm12, %xmm1       # alpha
    vmulsd  %xmm1, %xmm0, %xmm0

    movq    %rax, %rsi
    imulq   %r13, %rsi
    addq    %rcx, %rsi
    shlq    $3, %rsi
    addq    %r10, %rsi          # &tmp[i][j]
    vmovsd  %xmm0, (%rsi)

    incq    %rcx
    jmp     .L1_j_loop

.L1_next_i:
    incq    %rax
    jmp     .L1_i_loop
.L1_done_i:

    # ---------------------------------------------
    # Phase 2: D = tmp * C + beta * D
    #   i loop
    xorq    %rax, %rax          # i = 0
.L2_i_loop:
    cmpq    %r12, %rax
    jge     .L2_done_i

    # l loop
    xorq    %rcx, %rcx          # l = 0
.L2_l_loop:
    cmpq    %r15, %rcx
    jge     .L2_next_i

    # accumulator
    vxorpd  %xmm0, %xmm0, %xmm0

    # j loop
    xorq    %rdx, %rdx          # j = 0
.L2_j_loop:
    cmpq    %r13, %rdx
    jge     .L2_j_done

    # tmp[i][j] = tmp + (i*nj + j)*8
    movq    %rax, %rsi
    imulq   %r13, %rsi
    addq    %rdx, %rsi
    shlq    $3, %rsi
    addq    %r10, %rsi          # rsi = &tmp[i][j]

    # C[j][l] = C + (j*nl + l)*8
    movq    %rdx, %rdi
    imulq   %r15, %rdi
    addq    %rcx, %rdi
    shlq    $3, %rdi
    addq    %r9, %rdi           # rdi = &C[j][l]

    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rdx
    jmp     .L2_j_loop

.L2_j_done:
    # D[i][l] = acc + beta * D[i][l]
    # D address: D + (i*nl + l)*8
    movq    %rax, %rsi
    imulq   %r15, %rsi
    addq    %rcx, %rsi
    shlq    $3, %rsi
    addq    %rbx, %rsi          # rsi = &D[i][l]

    vmovsd  (%rsi), %xmm1       # D[i][l]
    vmovapd %xmm13, %xmm2       # beta
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)

    incq    %rcx
    jmp     .L2_l_loop

.L2_next_i:
    incq    %rax
    jmp     .L2_i_loop
.L2_done_i:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
