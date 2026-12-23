.text
.globl gemver
.type gemver, @function

gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Save alpha and beta to stack (they're in xmm0, xmm1)
    # I'll save them to local stack variables
    subq    $16, %rsp             # space for alpha, beta
    movsd   %xmm0, 0(%rsp)       # save alpha
    movsd   %xmm1, 8(%rsp)       # save beta

    # Now rsp is shifted by 16, so original stack slots are at:
    # 48+16=64(%rsp)=w, 56+16=72(%rsp)=x, 64+16=80(%rsp)=y, 72+16=88(%rsp)=z
    movq    64(%rsp), %r10       # w
    movq    72(%rsp), %r11       # x
    movq    80(%rsp), %rbx       # y
    movq    88(%rsp), %r12       # z

    # rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    # r10=w, r11=x, rbx=y, r12=z
    # 0(%rsp)=alpha, 8(%rsp)=beta

    # ============ STEP 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ============
    movq    $0, %rax

1:  cmpq    %rdi, %rax
    jge     2f

    # Row i
    movq    %rax, %r15
    imulq   %rdi, %r15
    imulq   $8, %r15
    leaq    (%rsi,%r15), %r13    # &A[i][0]

    movsd   0(%rdx,%rax,8), %xmm4    # u1[i]
    movsd   0(%r8,%rax,8), %xmm5     # u2[i]

    movq    $0, %r15

101:
    cmpq    %rdi, %r15
    jge     102f

    movsd   0(%r13,%r15,8), %xmm0
    movsd   0(%rcx,%r15,8), %xmm1
    movsd   0(%r9,%r15,8), %xmm2
    mulsd   %xmm1, %xmm4
    addsd   %xmm4, %xmm0
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm0
    movsd   %xmm0, 0(%r13,%r15,8)

    addq    $1, %r15
    jmp     101b

102:
    addq    $1, %rax
    jmp     1b

2:  # ============ STEP 2: x[i] += beta * sum_j A[j][i] * y[j] ============
    movq    $0, %rax

3:  cmpq    %rdi, %rax
    jge     4f

    xorpd   %xmm0, %xmm0          # dot = 0
    movq    $0, %r15

301:
    cmpq    %rdi, %r15
    jge     302f

    movq    %r15, %r13
    imulq   %rdi, %r13
    addq    %rax, %r13
    imulq   $8, %r13
    leaq    (%rsi,%r13), %r14

    movsd   0(%r14), %xmm1
    movsd   0(%rbx,%r15,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    addq    $1, %r15
    jmp     301b

302:
    movsd   8(%rsp), %xmm1        # beta
    mulsd   %xmm1, %xmm0
    movsd   0(%r11,%rax,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 0(%r11,%rax,8)

    addq    $1, %rax
    jmp     3b

4:  # ============ STEP 3: x[i] += z[i] ============
    movq    $0, %rax

5:  cmpq    %rdi, %rax
    jge     6f

    movsd   0(%r11,%rax,8), %xmm0
    movsd   0(%r12,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 0(%r11,%rax,8)

    addq    $1, %rax
    jmp     5b

6:  # ============ STEP 4: w[i] += alpha * sum_j A[i][j] * x[j] ============
    movq    $0, %rax

7:  cmpq    %rdi, %rax
    jge     8f

    # Row i
    movq    %rax, %r15
    imulq   %rdi, %r15
    imulq   $8, %r15
    leaq    (%rsi,%r15), %r13    # &A[i][0]

    xorpd   %xmm0, %xmm0          # dot = 0
    movq    $0, %r15

701:
    cmpq    %rdi, %r15
    jge     702f

    movsd   0(%r13,%r15,8), %xmm1
    movsd   0(%r11,%r15,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    addq    $1, %r15
    jmp     701b

702:
    movsd   0(%rsp), %xmm1        # alpha
    mulsd   %xmm1, %xmm0
    movsd   0(%r10,%rax,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 0(%r10,%rax,8)

    addq    $1, %rax
    jmp     7b

8:  # Done
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
