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
    subq    $32, %rsp

    # arguments: rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta
    # r8=tmp, r9=A, 16(%rbp)=B, 24(%rbp)=C, 32(%rbp)=D

    movq    %rdi, %r10        # ni
    movq    %rsi, %r11        # nj
    movq    %rdx, %r12        # nk
    movq    %rcx, %r13        # nl
    movq    %r8, %r14         # tmp
    movq    %r9, %r15         # A

    movq    16(%rbp), %rbx    # B
    movq    24(%rbp), %rcx    # C
    movq    32(%rbp), %rdx    # D

    # save alpha, beta
    movsd   %xmm0, -8(%rbp)
    movsd   %xmm1, -16(%rbp)

    # ---- Step 1: tmp = alpha * (A * B) ----
    xorl    %r8d, %r8d        # i
.L1_i:
    cmpq    %r10, %r8
    jge     .L1_done
    xorl    %r9d, %r9d        # j
.L1_j:
    cmpq    %r11, %r9
    jge     .L1_next_i

    vxorpd  %xmm0, %xmm0, %xmm0   # sum = 0 (scalar)
    xorl    %eax, %eax        # k
.L1_k:
    cmpq    %r12, %rax
    jge     .L1_store

    # A[i*nk + k]
    movq    %r12, %rsi
    imulq   %r8, %rsi
    addq    %rax, %rsi
    movsd   (%r15,%rsi,8), %xmm1
    mulsd   -8(%rbp), %xmm1   # alpha * A[i][k]

    # B[k*nj + j]
    movq    %r11, %rdi
    imulq   %rax, %rdi
    addq    %r9, %rdi
    movsd   (%rbx,%rdi,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    incq    %rax
    jmp     .L1_k

.L1_store:
    # tmp[i*nj + j] = sum
    movq    %r11, %rsi
    imulq   %r8, %rsi
    addq    %r9, %rsi
    movsd   %xmm0, (%r14,%rsi,8)

    incq    %r9
    jmp     .L1_j
.L1_next_i:
    incq    %r8
    jmp     .L1_i
.L1_done:

    # ---- Step 2: D = alpha*(A*B)*C + beta*D ----
    xorl    %r8d, %r8d        # i
.L2_i:
    cmpq    %r10, %r8
    jge     .L2_done
    xorl    %r9d, %r9d        # l
.L2_l:
    cmpq    %r13, %r9
    jge     .L2_next_i

    vxorpd  %xmm0, %xmm0, %xmm0   # sum = 0
    xorl    %eax, %eax        # j
.L2_j:
    cmpq    %r11, %rax
    jge     .L2_store

    # tmp[i*nj + j]
    movq    %r11, %rsi
    imulq   %r8, %rsi
    addq    %rax, %rsi
    movsd   (%r14,%rsi,8), %xmm1
    # C[j*nl + l]
    movq    %r13, %rdi
    imulq   %rax, %rdi
    addq    %r9, %rdi
    movsd   (%rcx,%rdi,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    incq    %rax
    jmp     .L2_j

.L2_store:
    # D[i*nl + l] = alpha * sum + beta * oldD
    movq    %r13, %rsi
    imulq   %r8, %rsi
    addq    %r9, %rsi
    movsd   (%rdx,%rsi,8), %xmm1    # old D
    mulsd   -8(%rbp), %xmm0         # alpha * sum
    mulsd   -16(%rbp), %xmm1        # beta * oldD
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx,%rsi,8)

    incq    %r9
    jmp     .L2_l
.L2_next_i:
    incq    %r8
    jmp     .L2_i
.L2_done:

    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mm2, .-mm2
