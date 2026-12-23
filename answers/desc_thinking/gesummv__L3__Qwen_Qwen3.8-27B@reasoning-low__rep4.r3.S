.text
.globl gesummv
.type gesummv, @function
.size gesummv, .-gesummv

gesummv:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r12            # r12 = n
    movq    %rsi, %r13            # r13 = A
    movq    %rdx, %r14            # r14 = B
    movq    %rcx, %rbx            # rbx = tmp
    movq    %r8, %r15             # r15 = x
    movq    %r9, %rbp             # rbp = y
                                # xmm0 = alpha, xmm1 = beta

    # ===== Pass 1: tmp[i] = alpha * dot(A[i], x) =====
    xorq    %rax, %rax
L1o:
    cmpq    %rax, %r12
    je      L1f
    movq    %rax, %rcx
    imulq   %r12, %rcx            # rcx = i * n
    leaq    (%r13, %rcx, 8), %rcx # rcx = &A[i][0]
    movq    %r15, %rdx            # rdx = x
    xorq    %rsi, %rsi            # j = 0
    vxorps  %ymm3, %ymm3, %ymm3   # accumulator = 0

L1i:
    cmpq    %rsi, %r12
    jge     L1h
    movq    %r12, %r8
    subq    %rsi, %r8
    cmpq    $4, %r8
    jl      L1t
    vmovupd (%rcx, %rsi, 8), %ymm4
    vmovupd (%rdx, %rsi, 8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    $4, %rsi
    jmp     L1i

L1t:
    testq   %r8, %r8
    je      L1h
    vmovsd  (%rcx, %rsi, 8), %xmm4
    vmulsd  (%rdx, %rsi, 8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    incq    %rsi
    decq    %r8
    testq   %r8, %r8
    je      L1h
    vmovsd  (%rcx, %rsi, 8), %xmm4
    vmulsd  (%rdx, %rsi, 8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    incq    %rsi
    decq    %r8
    testq   %r8, %r8
    je      L1h
    vmovsd  (%rcx, %rsi, 8), %xmm4
    vmulsd  (%rdx, %rsi, 8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    incq    %rsi

L1h:
    # Horizontal sum of ymm3 (4 doubles -> 1 double)
    vextractf128 $1, %ymm3, %xmm4
    vextractf128 $0, %ymm3, %xmm5
    vaddpd   %xmm5, %xmm4, %xmm4
    movhlps  %xmm4, %xmm5
    vaddsd   %xmm5, %xmm4, %xmm4
    vzeroupper
    vmulsd   %xmm0, %xmm4, %xmm4   # * alpha
    vmovsd   %xmm4, (%rbx, %rax, 8)
    incq     %rax
    jmp      L1o
L1f:

    # ===== Pass 2: y[i] = tmp[i] + beta * dot(B[i], x) =====
    xorq    %rax, %rax
L2o:
    cmpq    %rax, %r12
    je      L2f
    movq    %rax, %rcx
    imulq   %r12, %rcx
    leaq    (%r14, %rcx, 8), %rcx
    movq    %r15, %rdx
    xorq    %rsi, %rsi
    vxorps  %ymm3, %ymm3, %ymm3

L2i:
    cmpq    %rsi, %r12
    jge     L2h
    movq    %r12, %r8
    subq    %rsi, %r8
    cmpq    $4, %r8
    jl      L2t
    vmovupd (%rcx, %rsi, 8), %ymm4
    vmovupd (%rdx, %rsi, 8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    $4, %rsi
    jmp     L2i

L2t:
    testq   %r8, %r8
    je      L2h
    vmovsd  (%rcx, %rsi, 8), %xmm4
    vmulsd  (%rdx, %rsi, 8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    incq    %rsi
    decq    %r8
    testq   %r8, %r8
    je      L2h
    vmovsd  (%rcx, %rsi, 8), %xmm4
    vmulsd  (%rdx, %rsi, 8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    incq    %rsi
    decq    %r8
    testq   %r8, %r8
    je      L2h
    vmovsd  (%rcx, %rsi, 8), %xmm4
    vmulsd  (%rdx, %rsi, 8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    incq    %rsi

L2h:
    vextractf128 $1, %ymm3, %xmm4
    vextractf128 $0, %ymm3, %xmm5
    vaddpd   %xmm5, %xmm4, %xmm4
    movhlps  %xmm4, %xmm5
    vaddsd   %xmm5, %xmm4, %xmm4
    vzeroupper
    vmulsd   %xmm1, %xmm4, %xmm4       # * beta
    vmovsd   (%rbx, %rax, 8), %xmm5    # load tmp[i]
    vaddsd   %xmm4, %xmm5, %xmm4       # tmp[i] + beta*dot
    vmovsd   %xmm4, (%rbp, %rax, 8)    # store y[i]
    incq     %rax
    jmp      L2o
L2f:
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .note.GNU-stack,"",@progbits
