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

    # Save arguments in callee-saved registers
    movq    %rdi, %r12        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r14        # nk
    movq    %rcx, %r15        # nl
    movsd   %xmm0, -8(%rbp)   # alpha
    movsd   %xmm1, -16(%rbp)  # beta
    movq    %r8, -24(%rbp)    # tmp
    movq    %r9, -32(%rbp)    # A

    # Stack parameters: 
    #   at 16(%rbp) -> B
    #   at 24(%rbp) -> C
    #   at 32(%rbp) -> D
    movq    16(%rbp), %r10   # B
    movq    24(%rbp), %r11   # C
    movq    32(%rbp), %rbx   # D

    # Save these pointers
    movq    %r10, -40(%rbp)
    movq    %r11, -48(%rbp)
    movq    %rbx, -56(%rbp)

    # ---- First nested loop: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j] ----
    movq    -24(%rbp), %rdi   # tmp
    movq    -32(%rbp), %rsi   # A
    movq    -40(%rbp), %rdx   # B

    xorl    %ebx, %ebx        # i = 0
.Lloop1_i:
    cmpq    %r12, %rbx
    jge     .Lend1_i
    xorl    %ecx, %ecx        # j = 0
.Lloop1_j:
    cmpq    %r13, %rcx
    jge     .Lend1_j

    # Compute sum over k
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator = 0 (use ymm0)
    xorl    %r8d, %r8d            # k = 0

.Lloop1_k:
    cmpq    %r14, %r8
    jge     .Lend1_k

    # Load A[i][k] and B[k][j]
    # A offset: (i*nk + k)
    movq    %r12, %rax
    imulq   %r14, %rax
    addq    %rbx, %rax
    imulq   %r14, %rax
    addq    %r8, %rax
    movsd   (%rsi,%rax,8), %xmm1   # A_ik

    # B offset: (k*nj + j)
    movq    %r14, %rax
    imulq   %r13, %rax
    addq    %r8, %rax
    imulq   %r13, %rax
    addq    %rcx, %rax
    movsd   (%rdx,%rax,8), %xmm2   # B_kj

    mulsd   %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %r8
    jmp     .Lloop1_k
.Lend1_k:

    # Multiply sum by alpha
    mulsd   -8(%rbp), %xmm0

    # Store in tmp[i][j]
    movq    %r13, %rax
    imulq   %rbx, %rax
    addq    %rcx, %rax
    movsd   %xmm0, (%rdi,%rax,8)

    incq    %rcx
    jmp     .Lloop1_j
.Lend1_j:
    incq    %rbx
    jmp     .Lloop1_i
.Lend1_i:

    # ---- Second nested loop: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j] ----
    movq    -24(%rbp), %rdi   # tmp
    movq    -48(%rbp), %rsi   # C
    movq    -56(%rbp), %rdx   # D

    xorl    %ebx, %ebx        # i = 0
.Lloop2_i:
    cmpq    %r12, %rbx
    jge     .Lend2_i
    xorl    %ecx, %ecx        # j = 0
.Lloop2_j:
    cmpq    %r15, %rcx
    jge     .Lend2_j

    vxorpd  %ymm0, %ymm0, %ymm0   # accumulate sum over k
    xorl    %r8d, %r8d            # k = 0

.Lloop2_k:
    cmpq    %r13, %r8
    jge     .Lend2_k

    # tmp[i][k]
    movq    %r13, %rax
    imulq   %rbx, %rax
    addq    %r8, %rax
    movsd   (%rdi,%rax,8), %xmm1

    # C[k][j]
    movq    %r15, %rax
    imulq   %r8, %rax
    addq    %rcx, %rax
    movsd   (%rsi,%rax,8), %xmm2

    mulsd   %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %r8
    jmp     .Lloop2_k
.Lend2_k:

    # Load D[i][j]
    movq    %r15, %rax
    imulq   %rbx, %rax
    addq    %rcx, %rax
    movsd   (%rdx,%rax,8), %xmm1

    # beta * D[i][j] + sum
    mulsd   -16(%rbp), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0

    # Store D[i][j]
    movq    %r15, %rax
    imulq   %rbx, %rax
    addq    %rcx, %rax
    movsd   %xmm0, (%rdx,%rax,8)

    incq    %rcx
    jmp     .Lloop2_j
.Lend2_j:
    incq    %rbx
    jmp     .Lloop2_i
.Lend2_i:

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
