    .text
    .globl mvt
    .type mvt, @function
mvt:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsp, %r15
    andq    $-32, %rsp

    # Register assignment:
    #   ebx  = n
    #   r12  = x1 (rdx after swap)
    #   r14  = x2
    #   r13  = y_1
    #   r15  = y_2 (saved rsp goes away)
    #   rbp  = A

    movl    %edi, %ebx
    movq    %rcx, %r13
    movq    %r8,  %rsi          # rsi = y_2
    movq    %r9,  %rbp
    # x1 in rsi originally, need to move before overwriting
    movq    %rsi, %rdx          # wrong: rsi now y_2
    # redo properly:
    jmp     .Lsetup
    .Lsetup:

    # Re-do arg shuffle safely using the stack slot trick
    pushq   %rsi                # [rsp]   = x1
    pushq   %rdx                # [rsp+8] = x2
    movq    %rcx, %r13
    movq    %r8,  %r11
    movq    %r9,  %rbp
    movl    %edi, %ebx

    popq    %rdx                # rdx = x2
    popq    %rcx                # rcx = x1
    movq    %rcx, %r12
    movq    %rdx, %r14
    movq    %r11, %r15

    # ==== Phase 1: x1 += A * y_1 ====
    xorl    %edi, %edi
    movl    %ebx, %eax
    cmpl    $1, %eax
    jl      .Lp1done

.Lp1row:
    # rdi = i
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

    leaq    (%r12,%rdi,8), %rdx     # rdx = &y_2[i]  -- careful: use r15
    leaq    (%r15,%rdi,8), %rdx
    movsd   (%rdx), %xmm9

    xorl    %ecx, %ecx
    movl    %ebx, %r8d
    andl    $-2, %r8d
    pxor    %xmm0, %xmm0

    movl    %edi, %eax
    imull   %ebx, %eax
    leal    (%eax,%edi), %r10d      # r10d = i*n + i (A[i][i] offset)

    testl   %r8d, %r8d
    jz      .Lp2odd

.Lp2v:
    movl    %eax, %r9d
    addl    %ecx, %r9d              # r9d = i*n + k

    movsd   (%rbp,%r9,8), %xmm2     # A[i][k]
    movupd  (%rbp,%r9,8), %xmm3

    leaq    (%r14,%rcx,8), %rsi
    movsd   (%rsi), %xmm4
    mulsd   %xmm9, %xmm4
    addsd   %xmm4, %xmm0

    movsd   8(%rsi), %xmm5
    mulsd   %xmm9, %xmm5
    addsd   %xmm5, %xmm0

    addl    $2, %ecx
    cmpl    %r8d, %ecx
    jl      .Lp2v

.Lp2odd:
    cmpl    %ebx, %ecx
    jge     .Lp2reduce

    movl    %eax, %r9d
    addl    %ecx, %r9d
    movsd   (%rbp,%r9,8), %xmm2
    mulsd   %xmm9, %xmm2
    addsd   %xmm2, %xmm0

.Lp2reduce:
    leaq    (%r14,%rdi,8), %rsi
    movsd   (%rsi), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)

    incl    %edi
    cmpl    %ebx, %edi
    jl      .Lp2col

.Lp2done:
    movq    %r15, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mvt, .-mvt
