    .text
    .globl gemver
    .type gemver, @function
    .size gemver, .-gemver

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    // Save arguments to local variables
    // SysV: %rdi=n, %xmm0=alpha, %xmm1=beta, %rsi=A, %rdx=u1, %rcx=v1, %r8=u2, %r9=v2
    // Stack: 16(%rbp)=w, 24(%rbp)=x, 32(%rbp)=y, 40(%rbp)=z
    movq    %rdi, -8(%rbp)
    movsd   %xmm0, -16(%rbp)
    movsd   %xmm1, -24(%rbp)
    movq    %rsi, -32(%rbp)
    movq    %rdx, -40(%rbp)
    movq    %rcx, -48(%rbp)
    movq    %r8, -56(%rbp)
    movq    %r9, -64(%rbp)
    movq    16(%rbp), -72(%rbp)
    movq    24(%rbp), -80(%rbp)
    movq    32(%rbp), -88(%rbp)
    movq    40(%rbp), -96(%rbp)

    // ============================================================
    // STEP 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    // ============================================================
    movq    -8(%rbp), %rbx
    movq    -32(%rbp), %r12
    movq    -40(%rbp), %r13
    movq    -48(%rbp), %r14
    movq    -56(%rbp), %r15
    movq    -64(%rbp), %r11

    movq    %rbx, %r10
    shlq    $3, %r10              // r10 = n*8 (row stride)

    movq    %rbx, %r9
    shrq    $2, %r9               // r9 = n/4

    xorq    %rdi, %rdi
    leaq    (%r12), %rax
.s1_outer:
    cmpq    %rdi, %rbx
    jge     .s1_done

    movsd   (%r13, %rdi, 8), %xmm4
    movsd   (%r15, %rdi, 8), %xmm5
    movddup %xmm4, %ymm4
    movddup %xmm5, %ymm5

    leaq    (%r14), %rsi
    leaq    (%r11), %rdx
    movq    %rax, %r8
    movq    %r9, %rcx

.s1_inner4:
    testq   %rcx, %rcx
    jle     .s1_tail
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0
    vaddpd  (%r8), %ymm0, %ymm0
    vmovupd %ymm0, (%r8)
    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %r8
    decq    %rcx
    jmp     .s1_inner4

.s1_tail:
    movq    %rbx, %rcx
    andq    $3, %rcx
.s1_tail_loop:
    testq   %rcx, %rcx
    jle     .s1_next_row
    movsd   (%rsi), %xmm0
    mulsd   %xmm4, %xmm0
    movsd   (%rdx), %xmm1
    mulsd   %xmm5, %xmm1
    addsd   %xmm0, %xmm1
    addsd   (%r8), %xmm1
    movsd   %xmm1, (%r8)
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %r8
    decq    %rcx
    jmp     .s1_tail_loop

.s1_next_row:
    addq    %r10, %rax
    incq    %rdi
    jmp     .s1_outer
.s1_done:

    // ============================================================
    // STEP 2: x[i] += beta * (A^T * y)[i] + z[i]
    //         (A^T * y)[i] = sum_j A[j][i] * y[j]
    // ============================================================
    movq    -80(%rbp), %r13
    movq    -88(%rbp), %r14
    movq    -96(%rbp), %r15
    movsd   -24(%rbp), %xmm5
    movddup %xmm5, %ymm5

    xorq    %rdi, %rdi
.s2_outer4:
    cmpq    %rdi, %r9
    jge     .s2_tail

    vpxor   %ymm0, %ymm0, %ymm0

    leaq    (%r12, %rdi, 32), %rax
    leaq    (%r14), %rsi
    xorq    %rcx, %rcx

.s2_inner:
    cmpq    %rcx, %rbx
    jge     .s2_acc
    vmovupd (%rax), %ymm1
    movsd   (%rsi), %xmm2
    movddup %xmm2, %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    %r10, %rax
    addq    $8, %rsi
    incq    %rcx
    jmp     .s2_inner

.s2_acc:
    vmulpd  %ymm5, %ymm0, %ymm0
    vaddpd  (%r15, %rdi, 32), %ymm0, %ymm0
    vaddpd  (%r13, %rdi, 32), %ymm0, %ymm0
    vmovupd %ymm0, (%r13, %rdi, 32)

    incq    %rdi
    jmp     .s2_outer4

.s2_tail:
    movq    %rbx, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jle     .s2_done

    movq    %rbx, %r11
    subq    %rcx, %r11

    xorq    %rdi, %rdi
.s2_tail_outer:
    cmpq    %rdi, %rcx
    jge     .s2_done

    leaq    (%r11, %rdi), %rax
    shlq    $3, %rax
    leaq    (%r12, %rax), %rax
    leaq    (%r14), %rsi
    xorpd   %xmm0, %xmm0
    xorq    %rdx, %rdx

.s2_tail_inner:
    cmpq    %rdx, %rbx
    jge     .s2_tail_acc
    movsd   (%rax), %xmm1
    mulsd   (%rsi), %xmm1
    addsd   %xmm1, %xmm0
    addq    %r10, %rax
    addq    $8, %rsi
    incq    %rdx
    jmp     .s2_tail_inner

.s2_tail_acc:
    leaq    (%r11, %rdi), %rax
    mulsd   %xmm5, %xmm0
    movsd   (%r15, %rax, 8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   (%r13, %rax, 8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r13, %rax, 8)

    incq    %rdi
    jmp     .s2_tail_outer
.s2_done:

    // ============================================================
    // STEP 3: w[i] += alpha * (A * x)[i]
    //         (A * x)[i] = sum_j A[i][j] * x[j]
    // ============================================================
    movq    -80(%rbp), %r13
    movq    -72(%rbp), %r14
    movsd   -16(%rbp), %xmm5

    xorq    %rdi, %rdi
    leaq    (%r12), %rax
.s3_outer:
    cmpq    %rdi, %rbx
    jge     .s3_done

    vpxor   %ymm0, %ymm0, %ymm0

    leaq    (%r13), %rsi
    movq    %rax, %r8
    movq    %r9, %rcx

.s3_inner4:
    testq   %rcx, %rcx
    jle     .s3_tail
    vmovupd (%r8), %ymm1
    vmovupd (%rsi), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $32, %r8
    addq    $32, %rsi
    decq    %rcx
    jmp     .s3_inner4

.s3_tail:
    movq    %rbx, %rcx
    andq    $3, %rcx
.s3_tail_loop:
    testq   %rcx, %rcx
    jle     .s3_hsum
    movsd   (%r8), %xmm1
    mulsd   (%rsi), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r8
    addq    $8, %rsi
    decq    %rcx
    jmp     .s3_tail_loop

.s3_hsum:
    vextractf128 $0, %ymm0, %xmm1
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    movhlps %xmm1, %xmm1
    addsd %xmm1, %xmm1

    mulsd   %xmm5, %xmm1
    addsd   (%r14, %rdi, 8), %xmm1
    movsd   %xmm1, (%r14, %rdi, 8)

    addq    %r10, %rax
    incq    %rdi
    jmp     .s3_outer
.s3_done:

    vzeroupper
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
