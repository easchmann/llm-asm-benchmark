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
    pushq   %r10
    pushq   %r11
    subq    $16, %rsp

    // Save register arguments (stack args w,x,y,z remain at 16/24/32/40(%rbp))
    movq    %rdi, -8(%rbp)
    movsd   %xmm0, -16(%rbp)
    movsd   %xmm1, -24(%rbp)
    movq    %rsi, -32(%rbp)
    movq    %rdx, -40(%rbp)
    movq    %rcx, -48(%rbp)
    movq    %r8, -56(%rbp)
    movq    %r9, -64(%rbp)
    // row_stride = n * 8
    movq    -8(%rbp), %r10
    shlq    $3, %r10
    movq    %r10, -72(%rbp)

    // ============================================================
    // STEP 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    // ============================================================
    movq    -8(%rbp), %rbx
    movq    -32(%rbp), %r12
    movq    -40(%rbp), %r13
    movq    -48(%rbp), %r14
    movq    -56(%rbp), %r15
    movq    -64(%rbp), %r10
    movq    -72(%rbp), %r11

    leaq    (%r12), %rax
    xorq    %rdi, %rdi
.s1_outer:
    cmpq    %rdi, %rbx
    jge     .s1_done

    vbroadcastsd (%r13, %rdi, 8), %ymm6
    vbroadcastsd (%r15, %rdi, 8), %ymm7

    leaq    (%r14), %rsi
    leaq    (%r10), %rdx
    movq    %rbx, %rcx
    shrq    $2, %rcx

.s1_inner:
    testq   %rcx, %rcx
    jle     .s1_tail
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm6, %ymm1, %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm7, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm1
    vaddpd  (%rax), %ymm1, %ymm1
    vmovupd %ymm1, (%rax)
    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %rax
    decq    %rcx
    jmp     .s1_inner

.s1_tail:
    movq    %rbx, %rcx
    andq    $3, %rcx
.s1_tail_loop:
    testq   %rcx, %rcx
    jle     .s1_next_row
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm6, %xmm1, %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm7, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1
    vaddsd  (%rax), %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %rax
    decq    %rcx
    jmp     .s1_tail_loop

.s1_next_row:
    addq    %r11, %rax
    incq    %rdi
    jmp     .s1_outer
.s1_done:

    // ============================================================
    // STEP 2: x[i] += beta * (A^T * y)[i] + z[i]
    // Vectorize over groups of 4 i-values
    // ============================================================
    movq    24(%rbp), %r13
    movq    32(%rbp), %r14
    movq    40(%rbp), %r10
    movsd   -24(%rbp), %xmm5
    vbroadcastsd %xmm5, %ymm5
    movq    -72(%rbp), %r11

    movq    %rbx, %rcx
    shrq    $2, %rcx
    xorq    %rdi, %rdi

.s2_outer:
    cmpq    %rdi, %rcx
    jge     .s2_tail

    // r15 = byte offset into x/z for this group = g*32
    movq    %rdi, %r15
    shlq    $5, %r15
    leaq    (%r12, %r15), %rax

    vpxor   %ymm0, %ymm0, %ymm0
    leaq    (%r14), %rsi
    xorq    %rdx, %rdx

.s2_inner:
    cmpq    %rdx, %rbx
    jge     .s2_acc
    vmovupd (%rax), %ymm1
    vbroadcastsd (%rsi), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    %r11, %rax
    addq    $8, %rsi
    incq    %rdx
    jmp     .s2_inner

.s2_acc:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %ymm0, %ymm0
    vshufpd $1, %xmm0, %xmm0, %xmm0
    vaddpd  %xmm0, %xmm0, %xmm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vaddpd  (%r10, %r15), %ymm0, %ymm0
    vaddpd  (%r13, %r15), %ymm0, %ymm0
    vmovupd %ymm0, (%r13, %r15)

    incq    %rdi
    jmp     .s2_outer

.s2_tail:
    movq    %rbx, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jle     .s2_done

    movq    %rbx, %rdx
    subq    %rax, %rdx
    movq    %rdx, %rdi

.s2_tail_outer:
    cmpq    %rdi, %rbx
    jge     .s2_done

    movq    %rdi, %rax
    shlq    $3, %rax
    leaq    (%r12, %rax), %rax
    leaq    (%r14), %rsi
    xorq    %rcx, %rcx
    xorpd   %xmm0, %xmm0

.s2_tail_inner:
    cmpq    %rcx, %rbx
    jge     .s2_tail_acc
    vmovsd  (%rax), %xmm1
    vmulsd  (%rsi), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    %r11, %rax
    addq    $8, %rsi
    incq    %rcx
    jmp     .s2_tail_inner

.s2_tail_acc:
    mulsd   -24(%rbp), %xmm0
    movq    %rdi, %rax
    shlq    $3, %rax
    addsd   (%r10, %rax), %xmm0
    addsd   (%r13, %rax), %xmm0
    movsd   %xmm0, (%r13, %rax)

    incq    %rdi
    jmp     .s2_tail_outer
.s2_done:

    // ============================================================
    // STEP 3: w[i] += alpha * (A * x)[i]
    // ============================================================
    movq    24(%rbp), %r13
    movq    16(%rbp), %r14
    movq    -72(%rbp), %r11

    leaq    (%r12), %rax
    xorq    %rdi, %rdi

.s3_outer:
    cmpq    %rdi, %rbx
    jge     .s3_done

    vpxor   %ymm0, %ymm0, %ymm0
    leaq    (%r13), %rsi
    movq    %rbx, %rcx
    shrq    $2, %rcx

.s3_inner:
    testq   %rcx, %rcx
    jle     .s3_tail
    vmovupd (%rax), %ymm1
    vmovupd (%rsi), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $32, %rax
    addq    $32, %rsi
    decq    %rcx
    jmp     .s3_inner

.s3_tail:
    movq    %rbx, %rcx
    andq    $3, %rcx
.s3_tail_loop:
    testq   %rcx, %rcx
    jle     .s3_hsum
    vmovsd  (%rax), %xmm1
    vmulsd  (%rsi), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rax
    addq    $8, %rsi
    decq    %rcx
    jmp     .s3_tail_loop

.s3_hsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %ymm0, %ymm0
    vshufpd $1, %xmm0, %xmm0, %xmm0
    vaddpd  %xmm0, %xmm0, %xmm0
    mulsd   -16(%rbp), %xmm0
    movq    %rdi, %r15
    shlq    $3, %r15
    addsd   (%r14, %r15), %xmm0
    movsd   %xmm0, (%r14, %r15)

    incq    %rdi
    jmp     .s3_outer
.s3_done:

    vzeroupper
    addq    $16, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
