    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # Save arguments
    movq    %rdi, %rbx          # ni
    movq    %rsi, %r12          # nj
    movq    %rdx, %r13          # nk
    movq    %rcx, %r14          # nl
    vmovsd  %xmm0, -8(%rbp)     # alpha
    vmovsd  %xmm1, -16(%rbp)    # beta

    # Save pointer arguments on the stack
    movq    16(%rbp), %rax
    movq    %rax, -24(%rbp)     # tmp
    movq    24(%rbp), %rax
    movq    %rax, -32(%rbp)     # A
    movq    32(%rbp), %rax
    movq    %rax, -40(%rbp)     # B
    movq    40(%rbp), %rax
    movq    %rax, -48(%rbp)     # C
    movq    48(%rbp), %rax
    movq    %rax, -56(%rbp)     # D

    # ================= Part 1: tmp = alpha * A * B =================
    xorl    %r15d, %r15d        # i = 0
.L1_i:
    cmpq    %rbx, %r15
    jge     .L1_done

    # r9 = A + i*nk
    movq    -32(%rbp), %r9
    movq    %r13, %rax
    imulq   %r15, %rax
    leaq    (%r9,%rax,8), %r9

    # r8 = tmp + i*nj
    movq    -24(%rbp), %r8
    movq    %r12, %rax
    imulq   %r15, %rax
    leaq    (%r8,%rax,8), %r8

    # j = 0
    xorl    %r10d, %r10d
.L1_j:
    cmpq    %r12, %r10
    jge     .L1_next_i

    # sum = 0.0
    vxorpd  %xmm0, %xmm0, %xmm0

    # k = 0
    xorl    %r11d, %r11d
.L1_k:
    cmpq    %r13, %r11
    jge     .L1_store_tmp

    # alpha * A_row[k]
    vmovsd  (%r9,%r11,8), %xmm1
    vmovsd  -8(%rbp), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1

    # B[k*nj + j]
    movq    -40(%rbp), %rcx
    movq    %r12, %rax
    imulq   %r11, %rax
    addq    %r10, %rax
    vmovsd  (%rcx,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1

    # sum += alpha * A_row[k] * B[k*nj + j]
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %r11
    jmp     .L1_k

.L1_store_tmp:
    vmovsd  %xmm0, (%r8,%r10,8)   # tmp_row[j] = sum

    incq    %r10
    jmp     .L1_j

.L1_next_i:
    incq    %r15
    jmp     .L1_i

.L1_done:

    # ============ Part 2: D = beta*D + tmp * C ============
    xorl    %r15d, %r15d        # i = 0
.L2_i:
    cmpq    %rbx, %r15
    jge     .L2_done

    # r9 = D + i*nl
    movq    -56(%rbp), %r9
    movq    %r14, %rax
    imulq   %r15, %rax
    leaq    (%r9,%rax,8), %r9

    # r8 = tmp + i*nj
    movq    -24(%rbp), %r8
    movq    %r12, %rax
    imulq   %r15, %rax
    leaq    (%r8,%rax,8), %r8

    # j = 0
    xorl    %r10d, %r10d
.L2_j:
    cmpq    %r14, %r10
    jge     .L2_next_i

    # sum = D_row[j] * beta
    vmovsd  (%r9,%r10,8), %xmm0
    vmovsd  -16(%rbp), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0

    # k = 0
    xorl    %r11d, %r11d
.L2_k:
    cmpq    %r12, %r11
    jge     .L2_store_d

    # tmp_row[k]
    vmovsd  (%r8,%r11,8), %xmm1

    # C[k*nl + j]
    movq    -48(%rbp), %rcx
    movq    %r14, %rax
    imulq   %r11, %rax
    addq    %r10, %rax
    vmovsd  (%rcx,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1

    # sum += tmp_row[k] * C[k*nl + j]
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %r11
    jmp     .L2_k

.L2_store_d:
    vmovsd  %xmm0, (%r9,%r10,8)   # D_row[j] = sum

    incq    %r10
    jmp     .L2_j

.L2_next_i:
    incq    %r15
    jmp     .L2_i

.L2_done:

    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mm2, .-mm2
