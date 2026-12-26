.global mvt
.text
.type mvt, @function

mvt:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $16, %rsp

    # Save arguments into caller-saved registers and stack
    movq    %rdi, %r11        # n
    movq    %r9,  %r10        # A
    movq    %rdx, -8(%rbp)    # x2 (save for Part 2)
    movq    %r8,  -16(%rbp)   # y_2 (save for Part 2)

    testq   %r11, %r11
    jle     .Ldone

    # ============ Part 1: x1[i] += sum_j A[i*n+j] * y_1[j] ============
    movq    %rsi, %r9         # r9 = x1
    movq    %rcx, %r8         # r8 = y_1 (base)
    movq    %r10, %rdx        # rdx = &A[0] (start of row 0)
    xorl    %eax, %eax        # i = 0

.Lp1_outer:
    movq    %r8, %rsi         # rsi = &y_1[0]
    movq    %r11, %rcx        # rcx = n (inner loop count)
    xorpd   %xmm0, %xmm0      # acc = 0

.Lp1_inner:
    testq   %rcx, %rcx
    jle     .Lp1_add

    movsd   (%rdx), %xmm1
    mulsd   (%rsi), %xmm1
    addsd   %xmm1, %xmm0

    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rcx
    jmp     .Lp1_inner

.Lp1_add:
    leaq    (%r9, %rax, 8), %rsi
    movsd   (%rsi), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)

    incq    %rax
    cmpq    %r11, %rax
    jb      .Lp1_outer

    # ============ Part 2: x2[i] += sum_j A[j*n+i] * y_2[j] ============
    movq    -8(%rbp), %r9     # r9 = x2
    movq    -16(%rbp), %r8    # r8 = y_2 (base)
    xorl    %eax, %eax        # i = 0

.Lp2_outer:
    leaq    (%r10, %rax, 8), %rdx   # rdx = &A[0*n + i] = &A[i]
    movq    %r8, %rsi         # rsi = &y_2[0]
    movq    %r11, %rcx        # rcx = n (inner loop count)
    xorpd   %xmm0, %xmm0      # acc = 0

.Lp2_inner:
    testq   %rcx, %rcx
    jle     .Lp2_add

    movsd   (%rdx), %xmm1
    mulsd   (%rsi), %xmm1
    addsd   %xmm1, %xmm0

    leaq    (%rdx, %r11, 8), %rdx   # rdx += n*8 (stride to next row)
    addq    $8, %rsi
    decq    %rcx
    jmp     .Lp2_inner

.Lp2_add:
    leaq    (%r9, %rax, 8), %rsi
    movsd   (%rsi), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)

    incq    %rax
    cmpq    %r11, %rax
    jb      .Lp2_outer

.Ldone:
    leave
    ret

.size mvt, .-mvt
