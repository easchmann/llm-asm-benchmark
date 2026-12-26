.global mvt
.text
.type mvt, @function

mvt:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # %rdi=n, %rsi=x1, %rdx=x2, %rcx=y_1, %r8=y_2, %r9=A
    movq    %rdi, %r11    # n
    movq    %rsi, %r12    # x1
    movq    %rdx, %r13    # x2
    movq    %rcx, %r14    # y_1
    movq    %r8,  %r15    # y_2
    movq    %r9,  %rbx    # A

    testq   %r11, %r11
    jle     .Ldone

    # ============ Part 1: x1[i] += sum_j A[i*n+j] * y_1[j] ============
    movq    %rbx, %r10        # r10: pointer into A (starts at &A[0])
    xorl    %eax, %eax        # i = 0

.Lp1_outer:
    movq    %r11, %r9         # r9 = n (inner loop count)
    movq    %r14, %r8         # r8 = y_1 (reset to start each row)
    xorpd   %xmm0, %xmm0      # accumulator = 0

.Lp1_inner:
    testq   %r9, %r9
    jle     .Lp1_add

    movsd   (%r10), %xmm1
    mulsd   (%r8), %xmm1
    addsd   %xmm1, %xmm0

    addq    $8, %r10
    addq    $8, %r8
    decq    %r9
    jmp     .Lp1_inner

.Lp1_add:
    # x1[i] += xmm0
    leaq    (%r12, %rax, 8), %r8
    movsd   (%r8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r8)

    incq    %rax
    cmpq    %r11, %rax
    jb      .Lp1_outer

    # ============ Part 2: x2[i] += sum_j A[j*n+i] * y_2[j] ============
    xorl    %eax, %eax        # i = 0

.Lp2_outer:
    leaq    (%rbx, %rax, 8), %r10   # r10 = &A[0*n + i] = &A[i]
    movq    %r15, %r8               # r8 = y_2 (start)
    movq    %r11, %r9               # r9 = n (inner loop count)
    xorpd   %xmm0, %xmm0            # accumulator = 0

.Lp2_inner:
    testq   %r9, %r9
    jle     .Lp2_add

    movsd   (%r10), %xmm1
    mulsd   (%r8), %xmm1
    addsd   %xmm1, %xmm0

    leaq    (%r10, %r11, 8), %r10  # advance by n*8 bytes (stride to next row)
    addq    $8, %r8
    decq    %r9
    jmp     .Lp2_inner

.Lp2_add:
    # x2[i] += xmm0
    leaq    (%r13, %rax, 8), %r8
    movsd   (%r8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r8)

    incq    %rax
    cmpq    %r11, %rax
    jb      .Lp2_outer

.Ldone:
    addq    $40, %rsp
    ret

.size mvt, .-mvt
