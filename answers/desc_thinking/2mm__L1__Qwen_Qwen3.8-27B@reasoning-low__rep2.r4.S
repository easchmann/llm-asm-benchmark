    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # Save integer parameters to callee-saved registers
    movq    %rdi, %r12      # ni
    movq    %rsi, %r13      # nj
    movq    %rdx, %r14      # nk
    movq    %rcx, %r15      # nl

    # Save floating point parameters to stack
    movsd   %xmm0, 0(%rsp)   # alpha
    movsd   %xmm1, 8(%rsp)   # beta

    # Save pointer parameters
    # tmp is in r8, A is in r9 (5th and 6th integer/pointer args)
    # B, C, D are on the stack (7th, 8th, 9th integer/pointer args)
    movq    %r8, 16(%rsp)        # tmp
    movq    %r9, 24(%rsp)        # A
    movq    32(%rbp), %rax
    movq    %rax, 32(%rsp)       # B
    movq    40(%rbp), %rax
    movq    %rax, 40(%rsp)       # C
    movq    48(%rbp), %rax
    movq    %rax, 48(%rsp)       # D

    # ===== Part 1: tmp[i][j] = alpha * sum_k A[i*nk+k] * B[k*nj+j] =====
    movq    $0, %rax             # i = 0
.Lp1_i:
    cmpq    %r12, %rax
    jge     .Lp1_done

    # rcx = pointer to A row i  (A + i*nk*8)
    movq    %r14, %rdx
    imulq   %rax, %rdx           # i * nk
    shlq    $3, %rdx             # * 8
    movq    24(%rsp), %rcx       # A
    addq    %rdx, %rcx

    movq    $0, %r8              # j = 0
.Lp1_j:
    cmpq    %r13, %r8
    jge     .Lp1_next_i

    # k-loop: accumulate dot product
    xorpd   %xmm0, %xmm0         # sum = 0.0
    movq    $0, %r9              # k = 0
.Lp1_k:
    cmpq    %r14, %r9
    jge     .Lp1_k_done

    # Load A[i*nk + k]
    movsd   (%rcx, %r9, 8), %xmm1

    # Load B[k*nj + j]
    movq    %r9, %r10
    imulq   %r13, %r10           # k * nj
    addq    %r8, %r10            # k*nj + j
    shlq    $3, %r10             # byte offset
    movq    32(%rsp), %r11       # B
    movsd   (%r11, %r10), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r9
    jmp     .Lp1_k
.Lp1_k_done:

    # tmp[i*nj + j] = alpha * sum
    movsd   0(%rsp), %xmm1       # alpha
    mulsd   %xmm1, %xmm0

    movq    %rax, %r10
    imulq   %r13, %r10           # i * nj
    addq    %r8, %r10            # i*nj + j
    shlq    $3, %r10
    movq    16(%rsp), %r11       # tmp
    movsd   %xmm0, (%r11, %r10)

    incq    %r8
    jmp     .Lp1_j
.Lp1_next_i:
    incq    %rax
    jmp     .Lp1_i
.Lp1_done:

    # ===== Part 2: D[i][j] = beta*D[i*nl+j] + sum_k tmp[i*nj+k]*C[k*nl+j] =====
    movq    $0, %rax             # i = 0
.Lp2_i:
    cmpq    %r12, %rax
    jge     .Lp2_done

    # rcx = pointer to tmp row i  (tmp + i*nj*8)
    movq    %r13, %rdx
    imulq   %rax, %rdx           # i * nj
    shlq    $3, %rdx             # * 8
    movq    16(%rsp), %rcx       # tmp
    addq    %rdx, %rcx

    movq    $0, %r8              # j = 0
.Lp2_j:
    cmpq    %r15, %r8            # compare with nl
    jge     .Lp2_next_i

    # k-loop: accumulate dot product
    xorpd   %xmm0, %xmm0         # sum = 0.0
    movq    $0, %r9              # k = 0
.Lp2_k:
    cmpq    %r13, %r9            # compare with nj
    jge     .Lp2_k_done

    # Load tmp[i*nj + k]
    movsd   (%rcx, %r9, 8), %xmm1

    # Load C[k*nl + j]
    movq    %r9, %r10
    imulq   %r15, %r10           # k * nl
    addq    %r8, %r10            # k*nl + j
    shlq    $3, %r10
    movq    40(%rsp), %r11       # C
    movsd   (%r11, %r10), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r9
    jmp     .Lp2_k
.Lp2_k_done:

    # D[i*nl + j] = beta * D[i*nl + j] + sum
    movq    %rax, %r10
    imulq   %r15, %r10           # i * nl
    addq    %r8, %r10            # i*nl + j
    shlq    $3, %r10
    movq    48(%rsp), %r11       # D
    movsd   (%r11, %r10), %xmm1  # D[i*nl+j]
    movsd   8(%rsp), %xmm2       # beta
    mulsd   %xmm2, %xmm1         # beta * D[i*nl+j]
    addsd   %xmm0, %xmm1         # + sum
    movsd   %xmm1, (%r11, %r10)

    incq    %r8
    jmp     .Lp2_j
.Lp2_next_i:
    incq    %rax
    jmp     .Lp2_i
.Lp2_done:

    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret
    .size mm2, .-mm2
