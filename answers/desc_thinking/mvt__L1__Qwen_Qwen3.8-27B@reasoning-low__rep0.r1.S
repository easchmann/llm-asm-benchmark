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

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = x1
    movq    %rdx, %r14      # r14 = x2
    movq    %rcx, %r15      # r15 = y_1
    movq    %r8,  %rbp      # rbp = y_2
    movq    %r9,  %r10      # r10 = A

    # ========== PART 1: x1[i] += dot(A[i], y_1) ==========
    xorl    %eax, %eax
.Lp1_outer:
    cmpq    %rax, %r12
    je      .Lp1_done

    # rbx = &A[i*n], rcx = &y_1[0]
    movq    %rax, %rcx
    imulq   %r12, %rcx
    leaq    (%r10, %rcx, 8), %rbx
    movq    %r15, %rcx

    vxorps  %ymm0, %ymm0, %ymm0
    vxorps  %ymm1, %ymm1, %ymm1

    movq    %r12, %r11
    shrq    $3, %r11                # n/8 iterations of 8 elements

.Lp1_inner:
    testq   %r11, %r11
    jle     .Lp1_tail8

    vmovupd (%rbx), %ymm2
    vmulpd  (%rcx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovupd 32(%rbx), %ymm2
    vmulpd  32(%rcx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    addq    $64, %rbx
    addq    $64, %rcx
    decq    %r11
    jmp     .Lp1_inner

.Lp1_tail8:
    movq    %r12, %r11
    andq    $7, %r11                # n % 8 remaining
    cmpq    $4, %r11
    jl      .Lp1_singles
    vmovupd (%rbx), %ymm2
    vmulpd  (%rcx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rbx
    addq    $32, %rcx
    subq    $4, %r11

.Lp1_singles:
    testq   %r11, %r11
    jle     .Lp1_sum
    vmulsd  (%rbx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rbx
    addq    $8, %rcx
    decq    %r11
    jmp     .Lp1_singles

.Lp1_sum:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    movhlps %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vaddsd  (%r13, %rax, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13, %rax, 8)

    incq    %rax
    jmp     .Lp1_outer

.Lp1_done:
    # ========== PART 2: x2[i] += sum_j A[j*n+i] * y_2[j] ==========
    # Process 4 columns at a time using AVX2
    xorl    %eax, %eax
.Lp2_outer:
    movq    %rax, %rcx
    addq    $1, %rcx
    salq    $2, %rcx                # (eax+1)*4
    cmpq    %rcx, %r12
    jge     .Lp2_tail_outer

    # Full group of 4 columns starting at column eax*4
    # offset for column eax*4 in row 0: eax*4*8 = eax*32
    movq    %rax, %r11
    salq    $5, %r11                # r11 = eax * 32
    leaq    (%r10, %r11, 1), %rbx   # rbx = &A[0*n + eax*4]
    movq    %rbp, %r11              # r11 = &y_2[0]
    vxorps  %ymm0, %ymm0, %ymm0
    movq    %r12, %rcx              # rcx = row count

.Lp2_inner:
    testq   %rcx, %rcx
    jle     .Lp2_store4

    vmovupd (%rbx), %ymm1           # 4 consecutive A elements in row j
    vmovsd  (%r11), %xmm2           # y_2[j]
    vbroadcastsd %xmm2, %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    leaq    (%rbx, %r12, 8), %rbx   # next row: add n*8 to address
    addq    $8, %r11
    decq    %rcx
    jmp     .Lp2_inner

.Lp2_store4:
    # x2[eax*4 .. eax*4+3]
    movq    %rax, %r11
    salq    $5, %r11                # r11 = eax * 32
    leaq    (%r14, %r11, 1), %rbx   # rbx = &x2[eax*4]
    vmovupd (%rbx), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rbx)

    incq    %rax
    jmp     .Lp2_outer

.Lp2_tail_outer:
    # Handle remaining 1-3 columns with scalar operations
    movq    %rax, %rcx
    salq    $2, %rcx                # c = eax*4
    movq    %r12, %r11
    subq    %rcx, %r11              # remaining columns
    testq   %r11, %r11
    jle     .Lp2_done

.Lp2_tail_col:
    leaq    (%r10, %rcx, 8), %rbx   # &A[0*n + c]
    movq    %rbp, %r8               # &y_2[0]
    vxorps  %xmm0, %xmm0, %xmm0
    movq    %r12, %r9               # row count

.Lp2_tail_col_inner:
    testq   %r9, %r9
    jle     .Lp2_tail_col_store
    vmovsd  (%r8), %xmm1
    vmulsd  (%rbx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    leaq    (%rbx, %r12, 8), %rbx
    addq    $8, %r8
    decq    %r9
    jmp     .Lp2_tail_col_inner

.Lp2_tail_col_store:
    vaddsd  (%r14, %rcx, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r14, %rcx, 8)

    addq    $1, %rcx
    decq    %r11
    jne     .Lp2_tail_col

.Lp2_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
