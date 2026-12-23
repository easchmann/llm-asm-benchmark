.globl gemver
.type gemver, @function

gemver:
    push %rbp
    mov %rsp, %rbp
    sub $128, %rsp
    push %r12
    push %r13
    push %r14
    push %r15

    # Save arguments (System V ABI)
    # rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    # stack: w=[rbp+8], x=[rbp+16], y=[rbp+24], z=[rbp+32]
    movq %rdi, -8(%rbp)
    movsd %xmm0, -16(%rbp)
    movsd %xmm1, -24(%rbp)
    movq %rsi, -32(%rbp)
    movq %rdx, -40(%rbp)
    movq %rcx, -48(%rbp)
    movq %r8, -56(%rbp)
    movq %r9, -64(%rbp)
    movq 8(%rbp), -72(%rbp)
    movq 16(%rbp), -80(%rbp)
    movq 24(%rbp), -88(%rbp)
    movq 32(%rbp), -96(%rbp)

    # ============================================================
    # Step 1: A = A + u1*v1^T + u2*v2^T
    # A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    movq -8(%rbp), %r14
    test %r14, %r14
    je .step2
    movq -32(%rbp), %r15
    movq -40(%rbp), %r10
    movq -48(%rbp), %r11
    movq -56(%rbp), %r12
    movq -64(%rbp), %r13
    xor %rcx, %rcx

.s1_outer:
    movsd 0(%r10,%rcx,8), %xmm4
    movsd 0(%r12,%rcx,8), %xmm5
    mov %r14, %rax
    imul %rcx, %rax
    lea 0(%r15,%rax,8), %rsi
    xor %rdx, %rdx

.s1_inner:
    movsd 0(%r11,%rdx,8), %xmm2
    mulsd %xmm4, %xmm2
    movsd 0(%r13,%rdx,8), %xmm3
    mulsd %xmm5, %xmm3
    addsd %xmm3, %xmm2
    addsd 0(%rsi,%rdx,8), %xmm2
    movsd %xmm2, 0(%rsi,%rdx,8)
    inc %rdx
    cmp %r14, %rdx
    jb .s1_inner

    inc %rcx
    cmp %r14, %rcx
    jb .s1_outer

.step2:
    # ============================================================
    # Step 2: x = x + beta * A^T * y + z
    # x[i] += beta * sum_j(A[j*n + i] * y[j]) + z[i]
    # ============================================================
    movq -8(%rbp), %r14
    test %r14, %r14
    je .step3
    movq -32(%rbp), %r15
    movq -88(%rbp), %r10
    movq -80(%rbp), %r11
    movq -96(%rbp), %r12
    movsd -24(%rbp), %xmm1
    xor %rcx, %rcx

.s2_outer:
    xorpd %xmm0, %xmm0
    xor %rdx, %rdx

.s2_inner:
    mov %r14, %rax
    imul %rdx, %rax
    add %rcx, %rax
    shl $3, %rax
    movsd 0(%r15,%rax,1), %xmm2
    movsd 0(%r10,%rdx,8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    inc %rdx
    cmp %r14, %rdx
    jb .s2_inner

    mulsd %xmm1, %xmm0
    addsd 0(%r11,%rcx,8), %xmm0
    addsd 0(%r12,%rcx,8), %xmm0
    movsd %xmm0, 0(%r11,%rcx,8)

    inc %rcx
    cmp %r14, %rcx
    jb .s2_outer

.step3:
    # ============================================================
    # Step 3: w = w + alpha * A * x
    # w[i] += alpha * sum_j(A[i*n + j] * x[j])
    # ============================================================
    movq -8(%rbp), %r14
    test %r14, %r14
    je .done
    movq -32(%rbp), %r15
    movq -80(%rbp), %r10
    movq -72(%rbp), %r11
    movsd -16(%rbp), %xmm1
    xor %rcx, %rcx

.s3_outer:
    xorpd %xmm0, %xmm0
    xor %rdx, %rdx
    mov %r14, %rax
    imul %rcx, %rax
    lea 0(%r15,%rax,8), %rsi

.s3_inner:
    movsd 0(%rsi,%rdx,8), %xmm2
    movsd 0(%r10,%rdx,8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    inc %rdx
    cmp %r14, %rdx
    jb .s3_inner

    mulsd %xmm1, %xmm0
    addsd 0(%r11,%rcx,8), %xmm0
    movsd %xmm0, 0(%r11,%rcx,8)

    inc %rcx
    cmp %r14, %rcx
    jb .s3_outer

.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    leave
    ret

.size gemver, .-gemver
