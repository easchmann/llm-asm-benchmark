    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    subq    $64, %rsp

    # Arguments (System V):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = A
    # rcx = u1
    # r8  = v1
    # r9  = u2
    # [rsp+8]  = v2
    # [rsp+16] = w
    # [rsp+24] = x
    # [rsp+32] = y
    # [rsp+40] = z

    # Save arguments to registers/stack
    movq    %rdi, %r12      # n
    movq    %rdx, %r13      # A
    movq    %rcx, %r14      # u1
    movq    %r8,  %r15      # v1
    movq    %r9,  %rbx      # u2
    movq    8(%rsp),  %r11  # v2
    movq    16(%rsp), %r10  # w
    movq    24(%rsp), %r9   # x
    movq    32(%rsp), %r8   # y
    # z at 40(%rsp), we'll load when needed

    # Store alpha and beta to stack (they were in xmm0, xmm1)
    movsd   %xmm0, 48(%rsp)   # alpha
    movsd   %xmm1, 40(%rsp)   # beta

    # STEP 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    testq   %r12, %r12
    jle     .Lstep2

    xorl    %eax, %eax      # i = 0
.Ls1_i:
    cmpq    %r12, %rax
    jge     .Lstep2

    movsd   (%r14,%rax,8), %xmm6   # u1[i]
    movsd   (%rbx,%rax,8), %xmm7   # u2[i]

    xorl    %ecx, %ecx      # j = 0
.Ls1_j:
    cmpq    %r12, %rcx
    jge     .Ls1_ni

    # idx = i*n + j
    movq    %rax, %rdx
    imulq   %r12, %rdx
    addq    %rcx, %rdx
    lea     (%r13,%rdx,8), %rdx   # &A[i*n+j]

    movsd   (%r15,%rcx,8), %xmm2  # v1[j]
    mulsd   %xmm6, %xmm2          # u1[i]*v1[j]
    movsd   (%r11,%rcx,8), %xmm3  # v2[j]
    mulsd   %xmm7, %xmm3          # u2[i]*v2[j]
    addsd   %xmm2, %xmm3
    movsd   (%rdx), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rdx)

    incq    %rcx
    jmp     .Ls1_j
.Ls1_ni:
    incq    %rax
    jmp     .Ls1_i

.Lstep2:
    # STEP 2: x[i] += beta * sum_j A[j*n+i]*y[j]
    testq   %r12, %r12
    jle     .Lstep3

    xorl    %eax, %eax      # i = 0
.Ls2_i:
    cmpq    %r12, %rax
    jge     .Lstep3

    xorpd   %xmm2, %xmm2    # sum = 0.0
    xorl    %ecx, %ecx      # j = 0
.Ls2_j:
    cmpq    %r12, %rcx
    jge     .Ls2_ni

    # idx = j*n + i
    movq    %rcx, %rdx
    imulq   %r12, %rdx
    addq    %rax, %rdx
    lea     (%r13,%rdx,8), %rdx   # &A[j*n+i]

    movsd   (%rdx), %xmm3
    movsd   (%r8,%rcx,8), %xmm4   # y[j]
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2

    incq    %rcx
    jmp     .Ls2_j
.Ls2_ni:
    # x[i] += beta * sum
    movsd   40(%rsp), %xmm1   # beta
    mulsd   %xmm2, %xmm1
    movsd   (%r9,%rax,8), %xmm5
    addsd   %xmm1, %xmm5
    movsd   %xmm5, (%r9,%rax,8)

    incq    %rax
    jmp     .Ls2_i

.Lstep3:
    # STEP 3: x[i] += z[i]
    testq   %r12, %r12
    jle     .Lstep4

    movq    40(%rsp), %rdx    # z
    xorl    %eax, %eax
.Ls3_i:
    cmpq    %r12, %rax
    jge     .Lstep4

    movsd   (%rdx,%rax,8), %xmm2
    movsd   (%r9,%rax,8), %xmm5
    addsd   %xmm2, %xmm5
    movsd   %xmm5, (%r9,%rax,8)

    incq    %rax
    jmp     .Ls3_i

.Lstep4:
    # STEP 4: w[i] += alpha * sum_j A[i*n+j]*x[j]
    testq   %r12, %r12
    jle     .Lend

    xorl    %eax, %eax      # i = 0
.Ls4_i:
    cmpq    %r12, %rax
    jge     .Lend

    xorpd   %xmm2, %xmm2    # sum = 0.0
    xorl    %ecx, %ecx      # j = 0
.Ls4_j:
    cmpq    %r12, %rcx
    jge     .Ls4_ni

    # idx = i*n + j
    movq    %rax, %rdx
    imulq   %r12, %rdx
    addq    %rcx, %rdx
    lea     (%r13,%rdx,8), %rdx   # &A[i*n+j]

    movsd   (%rdx), %xmm3
    movsd   (%r9,%rcx,8), %xmm4   # x[j]
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2

    incq    %rcx
    jmp     .Ls4_j
.Ls4_ni:
    # w[i] += alpha * sum
    movsd   48(%rsp), %xmm0   # alpha
    mulsd   %xmm2, %xmm0
    movsd   (%r10,%rax,8), %xmm5
    addsd   %xmm0, %xmm5
    movsd   %xmm5, (%r10,%rax,8)

    incq    %rax
    jmp     .Ls4_i

.Lend:
    addq    $64, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size gemver, .-gemver
