.text
.globl mvt
.type mvt, @function
.size mvt, .-mvt

mvt:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    movq    %rdi, %r12      # n
    movq    %rsi, %r13      # x1
    movq    %rdx, %r14      # x2
    movq    %rcx, %r15      # y_1
    movq    %r8,  %rbp      # y_2
    movq    %r9,  %r10      # A

    # ===== PART 1: x1[i] += A[i] · y_1 =====
    xorl    %eax, %eax
.L1_outer:
    cmpq    %r12, %rax
    je      .L1_done

    # rbx = &A[i*n], rcx = y_1
    movq    %rax, %r11
    imulq   %r12, %r11
    leaq    (%r10, %r11, 8), %rbx
    movq    %r15, %rcx

    vxorps  %ymm0, %ymm0, %ymm0
    vxorps  %ymm1, %ymm1, %ymm1

    # Vector loop: process 8 doubles per iteration
    movq    %r12, %r11
    shrq    $3, %r11
.L1_vec:
    testq   %r11, %r11
    je      .L1_tail
    vmovupd (%rbx), %ymm2
    vmulpd  (%rcx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%rbx), %ymm2
    vmulpd  32(%rcx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $64, %rbx
    addq    $64, %rcx
    decq    %r11
    jmp     .L1_vec

    # Tail: remaining 0-7 elements, all scalar
.L1_tail:
    movq    %r12, %r11
    andq    $7, %r11
.L1_scalar:
    testq   %r11, %r11
    je      .L1_hsum
    vmovsd  (%rcx), %xmm2
    vmulsd  (%rbx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rbx
    addq    $8, %rcx
    decq    %r11
    jmp     .L1_scalar

.L1_hsum:
    # Horizontal sum: ymm0 = [a,b,c,d], ymm1 = [e,f,g,h]
    vaddpd  %ymm1, %ymm0, %ymm0       # ymm0 = [a+e, b+f, c+g, d+h]
    vextractf128 $1, %ymm0, %xmm1     # xmm1 = [c+g, d+h]
    vaddpd  %xmm1, %xmm0, %xmm0       # xmm0 = [a+e+c+g, b+f+d+h]
    movhlps %xmm0, %xmm1              # xmm1 low = b+f+d+h
    vaddsd  %xmm1, %xmm0, %xmm0       # xmm0[0] = total sum
    # Add to x1[i] and store
    vaddsd  (%r13, %rax, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13, %rax, 8)

    incq    %rax
    jmp     .L1_outer
.L1_done:

    # ===== PART 2: x2[c] += A^T[c] · y_2 =====
    # Process 4 columns at a time
    xorl    %eax, %eax
.L2_outer:
    movq    %rax, %r11
    addq    $4, %r11
    cmpq    %r12, %r11
    jg      .L2_tail

    # rbx = &A[0][rax] = A + rax*8
    movq    %rax, %r11
    salq    $3, %r11
    leaq    (%r10, %r11), %rbx
    movq    %rbp, %rcx

    vxorps  %ymm0, %ymm0, %ymm0
    movq    %r12, %r11

.L2_vec:
    testq   %r11, %r11
    je      .L2_store
    vmovupd (%rbx), %ymm1           # A[row][rax..rax+3]
    vmovsd  (%rcx), %xmm2           # y_2[row]
    vbroadcastsd %xmm2, %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    leaq    (%rbx, %r12, 8), %rbx   # advance to next row
    addq    $8, %rcx
    decq    %r11
    jmp     .L2_vec

.L2_store:
    leaq    (%r14, %rax, 8), %rbx   # &x2[rax]
    vaddpd  (%rbx), %ymm0, %ymm0
    vmovupd %ymm0, (%rbx)

    addq    $4, %rax
    jmp     .L2_outer

    # Tail: remaining 1-3 columns, one at a time
.L2_tail:
    cmpq    %r12, %rax
    jge     .L2_done
.L2_tail_col:
    leaq    (%r10, %rax, 8), %rbx
    movq    %rbp, %rcx

    vxorps  %xmm0, %xmm0, %xmm0
    movq    %r12, %r11

.L2_tail_inner:
    testq   %r11, %r11
    je      .L2_tail_store
    vmovsd  (%rbx), %xmm1
    vmulsd  (%rcx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    leaq    (%rbx, %r12, 8), %rbx
    addq    $8, %rcx
    decq    %r11
    jmp     .L2_tail_inner

.L2_tail_store:
    vaddsd  (%r14, %rax, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r14, %rax, 8)

    addq    $1, %rax
    jmp     .L2_tail

.L2_done:
    vzeroupper
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
