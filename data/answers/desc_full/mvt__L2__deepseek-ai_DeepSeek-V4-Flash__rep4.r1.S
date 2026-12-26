    .text
    .globl mvt
    .type mvt, @function

mvt:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi=n, rsi=x1, rdx=x2, rcx=y1, r8=y2, r9=A

    movq  %rdi, %r10        # n
    movq  %rsi, %r14        # x1
    movq  %rdx, %r15        # x2

    xorq  %r11, %r11        # i = 0
.L1:
    cmpq  %r11, %r10
    jle   .Ldone            # if i >= n, done

    # sum1 = 0, sum2 = 0
    vxorpd %xmm6, %xmm6, %xmm6
    vxorpd %xmm7, %xmm7, %xmm7

    xorq  %r12, %r12        # j = 0
.L3:
    cmpq  %r12, %r10
    jle   .L5               # if j >= n, done inner loop

    # index = i*n + j
    movq  %r11, %rax
    imulq %r10, %rax
    addq  %r12, %rax
    leaq  (%r9,%rax,8), %r13   # &A[i][j]

    # index_trans = j*n + i
    movq  %r12, %rbx
    imulq %r10, %rbx
    addq  %r11, %rbx
    leaq  (%r9,%rbx,8), %rdx   # &A[j][i]

    vmovsd (%r13), %xmm0       # a_ij
    vmovsd (%rdx), %xmm1       # a_ji

    # y1[j]
    vmovsd (%rcx,%r12,8), %xmm2
    # y2[j]
    vmovsd (%r8,%r12,8), %xmm3

    # sum1 += a_ij * y1[j]
    vmulsd %xmm0, %xmm2, %xmm0
    vaddsd %xmm0, %xmm6, %xmm6

    # sum2 += a_ji * y2[j]
    vmulsd %xmm1, %xmm3, %xmm1
    vaddsd %xmm1, %xmm7, %xmm7

    incq  %r12
    jmp   .L3

.L5:
    # x1[i] += sum1
    vmovsd (%r14,%r11,8), %xmm0
    vaddsd %xmm6, %xmm0, %xmm0
    vmovsd %xmm0, (%r14,%r11,8)

    # x2[i] += sum2
    vmovsd (%r15,%r11,8), %xmm0
    vaddsd %xmm7, %xmm0, %xmm0
    vmovsd %xmm0, (%r15,%r11,8)

    incq  %r11
    jmp   .L1

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size mvt, .-mvt
