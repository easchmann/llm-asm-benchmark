	.text
	.globl mm2
	.type mm2, @function

# System V AMD64 ABI:
# RDI=ni, RSI=nj, RDX=nk, RCX=nl, XMM0=alpha, XMM1=beta, R8=tmp, R9=A
# Stack: [RSP]=B, [RSP+8]=C, [RSP+16]=D

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8

    # Load B, C, D from stack
    # After 10 pushes (rbp + 9 regs), original RSP = current RSP + 80
    movq    80(%rsp), %r15      # B
    movq    88(%rsp), %r14      # C
    movq    96(%rsp), %r13      # D

    # Save alpha and beta on stack
    movsd   %xmm0, 104(%rsp)    # alpha
    movsd   %xmm1, 112(%rsp)    # beta

    # Load tmp and A from saved registers
    movq    -64(%rbp), %r8      # tmp
    movq    -56(%rbp), %r9      # A

    # rdi=ni, rsi=nj, rdx=nk, rcx=nl
    # r8=tmp, r9=A, r15=B, r14=C, r13=D

    # Step 1: tmp = A * B
    # tmp(i,j) = sum_m A(i,m)*B(m,j)
    movq    $0, %r12
.L1_i:
    cmpq    %rdi, %r12
    jge     .L1_end_i
    movq    $0, %r11
.L1_j:
    cmpq    %rsi, %r11
    jge     .L1_end_j
    xorpd   %xmm2, %xmm2
    movq    $0, %r10
.L1_m:
    cmpq    %rdx, %r10
    jge     .L1_end_m
    # A(i,m) = A[i*nk+m]
    movq    %r12, %rax
    imulq   %rdx, %rax
    addq    %r10, %rax
    movsd   (%r9,%rax,8), %xmm0
    # B(m,j) = B[m*nj+j]
    movq    %r10, %rbx
    imulq   %rsi, %rbx
    addq    %r11, %rbx
    movsd   (%r15,%rbx,8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm2
    incq    %r10
    jmp     .L1_m
.L1_end_m:
    # tmp(i,j) = tmp[i*nj+j]
    movq    %r12, %rax
    imulq   %rsi, %rax
    addq    %r11, %rax
    movsd   %xmm2, (%r8,%rax,8)
    incq    %r11
    jmp     .L1_j
.L1_end_j:
    incq    %r12
    jmp     .L1_i
.L1_end_i:

    # Step 2: D = alpha*(tmp*C) + beta*D
    # D(i,k) = alpha * sum_j tmp(i,j)*C(j,k) + beta * D(i,k)
    movq    $0, %r12
.L2_i:
    cmpq    %rdi, %r12
    jge     .L2_end_i
    movq    $0, %r10
.L2_k:
    cmpq    %rcx, %r10
    jge     .L2_end_k
    xorpd   %xmm2, %xmm2
    movq    $0, %r11
.L2_j:
    cmpq    %rsi, %r11
    jge     .L2_end_j
    # tmp(i,j) = tmp[i*nj+j]
    movq    %r12, %rax
    imulq   %rsi, %rax
    addq    %r11, %rax
    movsd   (%r8,%rax,8), %xmm0
    # C(j,k) = C[j*nl+k]
    movq    %r11, %rbx
    imulq   %rcx, %rbx
    addq    %r10, %rbx
    movsd   (%r14,%rbx,8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm2
    incq    %r11
    jmp     .L2_j
.L2_end_j:
    # result = alpha * xmm2 + beta * D_old(i,k)
    movsd   104(%rsp), %xmm0    # alpha
    mulsd   %xmm2, %xmm0        # xmm0 = alpha * sum
    # D_old(i,k) = D[i*nl+k]
    movq    %r12, %rax
    imulq   %rcx, %rax
    addq    %r10, %rax
    movsd   (%r13,%rax,8), %xmm1
    movsd   112(%rsp), %xmm3    # beta
    mulsd   %xmm1, %xmm3        # xmm3 = beta * D_old
    addsd   %xmm3, %xmm0        # xmm0 = alpha*sum + beta*D_old
    movsd   %xmm0, (%r13,%rax,8)
    incq    %r10
    jmp     .L2_k
.L2_end_k:
    incq    %r12
    jmp     .L2_i
.L2_end_i:

    # Epilogue
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size mm2, .-mm2
