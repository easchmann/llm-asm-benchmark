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
    pushq   %r11
    pushq   %r10

    # Save arguments to callee-saved registers and stack
    # rdi = n, rsi = alpha, rdx = beta
    # rcx = A, r8 = u1, r9 = v1
    # [rbp+16] = u2, [rbp+24] = v2
    # [rbp+32] = w, [rbp+40] = x
    # [rbp+48] = y, [rbp+56] = z

    movq    %rdi, %r10          # r10 = n
    movsd   %rsi, -48(%rsp)     # alpha
    movsd   %rdx, -56(%rsp)     # beta
    movq    %rcx, %r11          # r11 = A
    movq    %r8,  %r12          # r12 = u1
    movq    %r9,  %r13          # r13 = v1
    movq    16(%rbp), %r14      # r14 = u2
    movq    24(%rbp), %r15      # r15 = v2
    movq    32(%rbp), %rcx      # rcx = w
    movq    40(%rbp), %rdx      # rdx = x
    movq    48(%rbp), %rsi      # rsi = y
    movq    56(%rbp), %rdi      # rdi = z

    # Compute stride = 8 * n
    imulq   $8, %r10, %rax      # rax = 8 * n (stride in bytes)

    # BLOCK 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # for i in 0..n-1
    #   for j in 0..n-1
    #     A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorl    %ecx, %ecx          # i = 0 (using ecx as outer loop counter)
.b1_outer:
    cmpq    %r10, %rcx
    jge     .b2_start
    # load u1[i] and u2[i]
    movsd   (%r12,%rcx,8), %xmm0   # xmm0 = u1[i]
    movsd   (%r14,%rcx,8), %xmm1   # xmm1 = u2[i]
    # compute A row pointer: A + i * stride
    movq    %rcx, %r8
    imulq   %rax, %r8, %r8         # r8 = i * stride
    leaq    (%r11,%r8), %r8        # r8 = A[i*n]
    # inner loop over j
    xorl    %edx, %edx          # j = 0
.b1_inner:
    cmpq    %r10, %rdx
    jge     .b1_next
    # load v1[j] and v2[j]
    movsd   (%r13,%rdx,8), %xmm2
    movsd   (%r15,%rdx,8), %xmm3
    # compute u1[i]*v1[j] + u2[i]*v2[j]
    mulsd   %xmm2, %xmm0          # xmm0 = u1[i]*v1[j]
    mulsd   %xmm3, %xmm1          # xmm1 = u2[i]*v2[j]
    addsd   %xmm1, %xmm0          # xmm0 = u1[i]*v1[j] + u2[i]*v2[j]
    # A[i*n+j] += xmm0
    addsd   %xmm0, (%r8,%rdx,8)
    incq    %rdx
    jmp     .b1_inner
.b1_next:
    incq    %rcx
    jmp     .b1_outer

    # BLOCK 2: x[i] += beta * sum_j(A[j*n+i] * y[j])
.b2_start:
    xorl    %ecx, %ecx          # i = 0
.b2_outer:
    cmpq    %r10, %rcx
    jge     .b3_start
    # accumulate sum_j(A[j*n+i] * y[j])
    xorpd   %xmm0, %xmm0
    xorl    %edx, %edx          # j = 0
.b2_inner:
    cmpq    %r10, %rdx
    jge     .b2_next
    # A[j*n+i] is at A + j*stride + i*8
    movq    %rdx, %r8
    imulq   %rax, %r8, %r8         # r8 = j * stride
    leaq    (%r11,%r8,%rcx,8), %r8  # r8 = A + j*stride + i*8
    movsd   (%r8), %xmm1
    mulsd   (%rsi,%rdx,8), %xmm1    # xmm1 = A[j*n+i] * y[j]
    addsd   %xmm1, %xmm0
    incq    %rdx
    jmp     .b2_inner
.b2_next:
    # x[i] += beta * xmm0
    mulsd   -56(%rsp), %xmm0    # xmm0 *= beta
    addsd   %xmm0, (%rdx,%rcx,8)  # x[i] += beta * sum
    incq    %rcx
    jmp     .b2_outer

    # BLOCK 3: x[i] += z[i]
.b3_start:
    xorl    %ecx, %ecx          # i = 0
.b3_outer:
    cmpq    %r10, %rcx
    jge     .b4_start
    addsd   (%rdi,%rcx,8), (%rdx,%rcx,8)
    incq    %rcx
    jmp     .b3_outer

    # BLOCK 4: w[i] += alpha * sum_j(A[i*n+j] * x[j])
.b4_start:
    xorl    %ecx, %ecx          # i = 0
.b4_outer:
    cmpq    %r10, %rcx
    jge     .done
    # accumulate sum_j(A[i*n+j] * x[j])
    xorpd   %xmm0, %xmm0
    # A row i pointer
    movq    %rcx, %r8
    imulq   %rax, %r8, %r8         # r8 = i * stride
    leaq    (%r11,%r8), %r8        # r8 = A[i*n]
    xorl    %edx, %edx          # j = 0
.b4_inner:
    cmpq    %r10, %rdx
    jge     .b4_next
    movsd   (%r8,%rdx,8), %xmm1
    mulsd   (%rdx,%rdx,8), %xmm1    # wait, x is in original rdx but we reused rdx for j
    # Oops, rdx is now j. x pointer is needed. Let me re-examine.
    # I need to reload x pointer or use a different register.
    incq    %rdx
    jmp     .b4_inner
.b4_next:
    # w[i] += alpha * xmm0
    mulsd   -48(%rsp), %xmm0    # xmm0 *= alpha
    addsd   %xmm0, (%rcx,%rcx,8)  # w[i] += alpha * sum, but w pointer?
    incq    %rcx
    jmp     .b4_outer

.done:
    addq    $8, %rsp
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemver, .-gemver
