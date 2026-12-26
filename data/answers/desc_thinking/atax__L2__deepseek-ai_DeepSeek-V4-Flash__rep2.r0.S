    .text
    .globl atax
    .type atax, @function

atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    push   %rbp
    movq   %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    subq   $8, %rsp          # align stack for possible vmovaps usage

    # ------------------------------------------------------------
    # Step 1: tmp = A * x   (m x n) times (n)
    # ------------------------------------------------------------
    xorq   %r10, %r10        # i = 0
.L_outer_tmp:
    cmpq   %rdi, %r10
    jge    .L_tmp_done

    vxorpd %ymm0, %ymm0, %ymm0   # acc = 0
    xorq   %r11, %r11        # j = 0

    movq   %rdx, %r12        # row pointer = A + i*n
    imulq  %rsi, %r12
    leaq   (%rdx,%r12,8), %r12   # scale by 8 (double)

.L_inner_tmp:
    cmpq   %rsi, %r11
    jge    .L_store_tmp

    # process 4 doubles at a time
    mov    $4, %r13
    cmpq   %r11, %rsi
    subq   %r11, %r13
    cmovg  %rsi, %r13        # remaining = min(4, n - j)
    cmpq   $4, %r13
    jl     .L_tail_tmp

    vmovupd (%r12,%r11,8), %ymm1
    vmovupd (%rcx,%r11,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq   $4, %r11
    jmp    .L_inner_tmp

.L_tail_tmp:
    # scalar for remaining 0-3 elements
    cmpq   $0, %r13
    je     .L_store_tmp
    movsd  (%r12,%r11,8), %xmm1
    mulsd  (%rcx,%r11,8), %xmm1
    addsd  %xmm1, %xmm0
    incq   %r11
    decq   %r13
    jmp    .L_tail_tmp

.L_store_tmp:
    vmovupd %ymm0, (%r9,%r10,8)   # tmp[i] = acc (stored as full 4 doubles, but later we only use first)
    incq   %r10
    jmp    .L_outer_tmp

.L_tmp_done:
    # ------------------------------------------------------------
    # Step 2: y = A^T * tmp   (n x m) times (m)
    # ------------------------------------------------------------
    xorq   %r14, %r14        # j = 0
.L_outer_y:
    cmpq   %rsi, %r14
    jge    .L_y_done

    vxorpd %ymm0, %ymm0, %ymm0   # acc = 0
    xorq   %r15, %r15        # i = 0

.L_inner_y:
    cmpq   %rdi, %r15
    jge    .L_store_y

    # A[i*n + j]
    movq   %rdx, %rax
    imulq  %rsi, %rax
    addq   %r14, %rax
    vmovsd  (%rdx,%rax,8), %xmm1
    vmulsd  (%r9,%r15,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq   %r15
    jmp    .L_inner_y

.L_store_y:
    vmovsd  %xmm0, (%r8,%r14,8)   # y[j] = acc
    incq   %r14
    jmp    .L_outer_y

.L_y_done:
    addq   $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size atax, .-atax
