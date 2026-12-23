    .text
    .globl mvt
    .type mvt, @function
mvt:
    pushq   %rbp
    movq    %rsp, %rbp          # base frame
    pushq   %rbx                # saved at rbp-8
    pushq   %r12                # saved at rbp-16
    pushq   %r13                # saved at rbp-24
    pushq   %r14                # saved at rbp-32
    pushq   %r15                # saved at rbp-40

    # Register assignment:
    #   ebx  = n
    #   r12  = x1
    #   r14  = x2
    #   r13  = y_1
    #   r15  = y_2
    #   rbp  = A

    movl    %edi, %ebx
    movq    %rdx, %r14          # x2
    movq    %rsi, %r12          # x1  (must do before overwriting rsi)
    movq    %rcx, %r13          # y_1
    movq    %r8,  %r15          # y_2
    movq    %r9,  %rbp          # A

    # ==== Phase 1: x1 += A * y_1 ====
    xorl    %edi, %edi
    cmpl    %ebx, %edi
    jge     .Lp1done

.Lp1row:
    movl    %edi, %eax
    imull   %ebx, %eax
    leaq    (%rbp,%rax,8), %rsi     # rsi = &A[i*n]
    leaq    (%r12,%rdi,8), %rdx     # rdx = &x1[i]

    pxor    %xmm0, %xmm0
    xorl    %ecx, %ecx

    movl    %ebx, %r8d
    andl    $-4, %r8d
    testl   %r8d, %r8d
    jz      .Lp1tail

.Lp1v:
    movupd  (%r13,%rcx,8), %xmm2
    movupd  (%rsi,%rcx,8), %xmm3
    mulpd   %xmm2, %xmm3
    addpd   %xmm3, %xmm0

    movupd  16(%r13,%rcx,8), %xmm4
    movupd  16(%rsi,%rcx,8), %xmm5
    mulpd   %xmm4, %xmm5
    addpd   %xmm5, %xmm0

    addl    $4, %ecx
    cmpl    %r8d, %ecx
    jl      .Lp1v

.Lp1tail:
    movsd   %xmm0, %xmm1
    unpckhpd %xmm0, %xmm1
    addsd   %xmm1, %xmm0

    movl    %ecx, %eax
.Lp1s:
    cmpl    %ebx, %eax
    jge     .Lp1reduce
    movsd   (%r13,%rax,8), %xmm1
    mulsd   (%rsi,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    incl    %eax
    jmp     .Lp1s

.Lp1reduce:
    movsd   (%rdx), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx)

    incl    %edi
    cmpl    %ebx, %edi
    jl      .Lp1row

.Lp1done:

    # ==== Phase 2: x2 += A^T * y_2 ====
    xorl    %edi, %edi
.Lp2col:
    cmpl    %ebx, %edi
    jge     .Lp2done

    # scalar y2[i]
    movsd   (%r15,%rdi,8), %xmm9

    # dot = sum_k A[i*n + k] * y2[k]
    leaq    (%rbp,%rdi,8), %r8      # r8 = &A[i*n]  (i*n scaled!)
    movl    %edi, %eax
    imull   %ebx, %eax
    leaq    (%rbp,%rax,8), %r8      # r8 = &A[i*n]

    pxor    %xmm0, %xmm0
    xorl    %ecx, %ecx

    movl    %ebx, %r10d
    andl    $-4, %r10d
    testl   %r10d, %r10d
    jz      .Lp2tail

.Lp2v:
    movupd  (%r8,%rcx,8),   %xmm2
    movupd  16(%r8,%rcx,8), %xmm4
    movupd  (%r15,%rcx,8),   %xmm3
    movupd  16(%r15,%rcx,8), %xmm5
    mulpd   %xmm3, %xmm2
    mulpd   %xmm5, %xmm4
    addpd   %xmm2, %xmm0
    addpd   %xmm4, %xmm0

    addl    $4, %ecx
    cmpl    %r10d, %ecx
    jl      .Lp2v

.Lp2tail:
    movsd   %xmm0, %xmm1
    unpckhpd %xmm0, %xmm1
    addsd   %xmm1, %xmm0

    movl    %ecx, %eax
.Lp2s:
    cmpl    %ebx, %eax
    jge     .Lp2reduce
    movsd   (%r8,%rax,8), %xmm1
    mulsd   (%r15,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    incl    %eax
    jmp     .Lp2s

.Lp2reduce:
    movsd   (%r14,%rdi,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r14,%rdi,8)

    incl    %edi
    cmpl    %ebx, %edi
    jl      .Lp2col

.Lp2done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mvt, .-mvt
