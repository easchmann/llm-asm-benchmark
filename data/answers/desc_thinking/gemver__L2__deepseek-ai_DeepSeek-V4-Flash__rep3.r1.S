    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r10          # n
    testq   %r10, %r10
    jz      .Lend

    # Stack: 16->w, 24->x, 32->y, 40->z
    movq    16(%rbp), %r14      # w
    movq    24(%rbp), %r15      # x
    movq    32(%rbp), %rbx      # y
    movq    40(%rbp), %r13      # z

    # ---- Step 1 ----
    xorq    %r11, %r11          # i = 0
.L1_outer:
    cmpq    %r10, %r11
    jge     .L2_start

    movq    %r11, %rax
    imulq   %r10, %rax
    leaq    (%rsi,%rax,8), %r12 # r12 = &A[i*n]

    movsd   (%rdx,%r11,8), %xmm2    # ui1
    movsd   (%r8,%r11,8), %xmm3     # ui2

    xorq    %rax, %rax          # j = 0
.L1_inner:
    cmpq    %r10, %rax
    jge     .L1_next

    movsd   (%rcx,%rax,8), %xmm4    # v1[j]
    mulsd   %xmm2, %xmm4
    movsd   (%r9,%rax,8), %xmm5     # v2[j]
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4

    movsd   (%r12,%rax,8), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%r12,%rax,8)

    incq    %rax
    jmp     .L1_inner
.L1_next:
    incq    %r11
    jmp     .L1_outer

    # ---- Step 2 ----
.L2_start:
    xorq    %r11, %r11          # i = 0
.L2_outer:
    cmpq    %r10, %r11
    jge     .L3_start

    xorpd   %xmm6, %xmm6        # sum = 0
    xorq    %rax, %rax          # j = 0
.L2_inner:
    cmpq    %r10, %rax
    jge     .L2_done

    movq    %rax, %rcx
    imulq   %r10, %rcx
    addq    %r11, %rcx
    movsd   (%rsi,%rcx,8), %xmm4   # A[j*n+i]
    movsd   (%rbx,%rax,8), %xmm5   # y[j]
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm6

    incq    %rax
    jmp     .L2_inner
.L2_done:
    mulsd   %xmm1, %xmm6         # beta*sum
    movsd   (%r13,%r11,8), %xmm4 # z[i]
    addsd   %xmm4, %xmm6
    movsd   (%r15,%r11,8), %xmm5 # x[i]
    addsd   %xmm5, %xmm6
    movsd   %xmm6, (%r15,%r11,8)

    incq    %r11
    jmp     .L2_outer

    # ---- Step 3 ----
.L3_start:
    xorq    %r11, %r11          # i = 0
.L3_outer:
    cmpq    %r10, %r11
    jge     .Lend

    movq    %r11, %rax
    imulq   %r10, %rax
    leaq    (%rsi,%rax,8), %r12 # &A[i*n]

    xorpd   %xmm6, %xmm6        # sum = 0
    xorq    %rax, %rax          # j = 0
.L3_inner:
    cmpq    %r10, %rax
    jge     .L3_done

    movsd   (%r12,%rax,8), %xmm4   # A[i*n+j]
    movsd   (%r15,%rax,8), %xmm5   # x[j]
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm6

    incq    %rax
    jmp     .L3_inner
.L3_done:
    mulsd   %xmm0, %xmm6         # alpha*sum
    movsd   (%r14,%r11,8), %xmm4 # w[i]
    addsd   %xmm4, %xmm6
    movsd   %xmm6, (%r14,%r11,8)

    incq    %r11
    jmp     .L3_outer

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemver, .-gemver
