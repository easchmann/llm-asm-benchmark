.text
.globl gemver
.type gemver, @function

gemver:
    # System V x86-64 calling convention:
    # rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # xmm0 = alpha, xmm1 = beta
    # w, x, y, z are on the stack at 8, 16, 24, 32(%rsp)

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After pushing 5 registers (40 bytes), original stack args are at:
    # 48(%rsp)=w, 56(%rsp)=x, 64(%rsp)=y, 72(%rsp)=z
    movq    48(%rsp), %r10       # w
    movq    56(%rsp), %r11       # x
    movq    64(%rsp), %rbx       # y
    movq    72(%rsp), %r12       # z

    # Save alpha and beta
    subq    $16, %rsp
    movsd   %xmm0, 0(%rsp)       # save alpha
    movsd   %xmm1, 8(%rsp)       # save beta

    # ============ STEP 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ============
    movq    $0, %rax              # i = 0

1:  cmpq    %rdi, %rax
    jge     2f

    # Row i of A
    movq    %rax, %r14
    imulq   %rdi, %r14
    imulq   $8, %r14
    leaq    (%rsi,%r14), %r13    # &A[i][0]

    # Load u1[i] and u2[i]
    movsd   0(%rdx,%rax,8), %xmm4
    vcvtsd2psq %xmm4, %xmm4
    vmovddup %xmm4, %ymm4        # broadcast u1[i] to all 4 lanes

    movsd   0(%r8,%rax,8), %xmm5
    vcvtsd2psq %xmm5, %xmm5
    vmovddup %xmm5, %ymm5        # broadcast u2[i] to all 4 lanes

    # Vectorized column loop
    movq    $0, %r14              # j = 0 (in doubles)

101:
    # Check if we have at least 4 elements remaining
    subq    %r14, %rdi
    cmpq    $4, %rdi
    jl      102f
    leaq    0(%rdi,%r14), %rdi    # restore rdi = n

    # Load 4 doubles from A[i][j..j+3]
    vmovupd (%r13,%r14,8), %ymm0
    # Load 4 doubles from v1[j..j+3]
    vmovupd (%rcx,%r14,8), %ymm1
    # Load 4 doubles from v2[j..j+3]
    vmovupd (%r9,%r14,8), %ymm2

    # Compute u1[i]*v1[j..j+3]
    vmulpd  %ymm4, %ymm1, %ymm1
    # Compute u2[i]*v2[j..j+3]
    vmulpd  %ymm5, %ymm2, %ymm2
    # Add: A + u1*v1 + u2*v2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    # Store back
    vmovupd %ymm0, (%r13,%r14,8)

    addq    $4, %r14
    jmp     101b

102:
    # Scalar tail
    cmpq    %rdi, %r14
    jge     103f

    movsd   0(%r13,%r14,8), %xmm0
    movsd   0(%rcx,%r14,8), %xmm1
    mulsd   %xmm4, %xmm1
    addsd   %xmm1, %xmm0
    movsd   0(%r9,%r14,8), %xmm2
    mulsd   %xmm5, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, 0(%r13,%r14,8)

    addq    $1, %r14
    jmp     102b

103:
    addq    $1, %rax
    jmp     1b

2:  # ============ STEP 2: x[i] += beta * sum_j A[j][i] * y[j] ============
    movq    $0, %rax              # i = 0 (column index)

3:  cmpq    %rdi, %rax
    jge     4f

    # Compute dot product of column i of A with y
    xorpd   %xmm0, %xmm0          # dot = 0
    movq    $0, %r14              # j = 0 (row index)

301:
    cmpq    %rdi, %r14
    jge     302f

    # A[j][i] is at A + (j*n + i)*8
    movq    %r14, %r15
    imulq   %rdi, %r15
    addq    %rax, %r15
    imulq   $8, %r15
    leaq    (%rsi,%r15), %r13

    movsd   0(%r13), %xmm1        # A[j][i]
    movsd   0(%rbx,%r14,8), %xmm2 # y[j]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    addq    $1, %r14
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
    movq    $0, %rax              # i = 0

5:  cmpq    %rdi, %rax
    jge     6f

    movsd   0(%r11,%rax,8), %xmm0
    movsd   0(%r12,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 0(%r11,%rax,8)

    addq    $1, %rax
    jmp     5b

6:  # ============ STEP 4: w[i] += alpha * sum_j A[i][j] * x[j] ============
    movq    $0, %rax              # i = 0

7:  cmpq    %rdi, %rax
    jge     8f

    # Row i of A
    movq    %rax, %r15
    imulq   %rdi, %r15
    imulq   $8, %r15
    leaq    (%rsi,%r15), %r13    # &A[i][0]

    # Compute dot product of row i of A with x
    xorpd   %xmm0, %xmm0          # dot = 0
    movq    $0, %r14              # j = 0

701:
    cmpq    %rdi, %r14
    jge     702f

    movsd   0(%r13,%r14,8), %xmm1
    movsd   0(%r11,%r14,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    addq    $1, %r14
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
