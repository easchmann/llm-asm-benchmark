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
    subq    $32, %rsp

    // Save scalar args
    movq    %rdi, %rbx              // rbx = n
    movsd   %xmm0, -64(%rbp)        // alpha
    movsd   %xmm1, -72(%rbp)        // beta
    movq    %rsi, %r12              // r12 = A
    // row_stride = n * 8
    movq    %rbx, %r10
    shlq    $3, %r10
    movq    %r10, %r11              // r11 = n*8

    // ============================================================
    // STEP 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    // ============================================================
    movq    %rdx, %r13              // r13 = u1
    movq    %rcx, %r14              // r14 = v1
    movq    %r8,  %r15              // r15 = u2
    movq    %r9,  %r10              // r10 = v2

    leaq    (%r12), %rax            // rax = A
    xorq    %rdi, %rdi              // i = 0

.s1_outer:
    cmpq    %rdi, %rbx
    jge     .s1_done

    vbroadcastsd (%r13, %rdi, 8), %ymm6   // u1[i]
    vbroadcastsd (%r15, %rdi, 8), %ymm7   // u2[i]

    leaq    (%r14), %rsi            // rsi = v1
    leaq    (%r10), %rdx            // rdx = v2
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
    addq    %r11, %rax              // next row of A
    incq    %rdi
    jmp     .s1_outer
.s1_done:

    // ============================================================
    // STEP 2: x[i] += beta * (A^T * y)[i] + z[i]
    // ============================================================
    movq    24(%rbp), %r13          // r13 = x
    movq    32(%rbp), %r14          // r14 = y
    movq    40(%rbp), %r10          // r10 = z
    movsd   -72(%rbp), %xmm5        // beta
    vbroadcastsd %xmm5, %ymm5

    movq    %rbx, %rcx
    shrq    $2, %rcx
    xorq    %rdi, %rdi              // g = 0

.s2_outer:
    cmpq    %rdi, %rcx
    jge     .s2_tail

    movq    %rdi, %r15
    shlq    $5, %r15                // r15 = g*32
    leaq    (%r12, %r15), %rax      // rax = A + 4g (element offset)

    vpxor   %ymm0, %ymm0, %ymm0
    leaq    (%r14), %rsi            // rsi = y
    xorq    %rdx, %rdx              // j = 0

.s2_inner:
    cmpq    %rdx, %rbx
    jge     .s2_acc
    vmovupd (%rax), %ymm1           // A[j][4g..4g+3]
    vbroadcastsd (%rsi), %ymm2      // y[j]
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    %r11, %rax
    addq    $8, %rsi
    incq    %rdx
    jmp     .s2_inner

.s2_acc:
    vmulpd  %ymm5, %ymm0, %ymm0           // beta * (A^T y)[4g..4g+3]
    vaddpd  (%r10, %r15), %ymm0, %ymm0   // += z[4g..4g+3]
    vaddpd  (%r13, %r15), %ymm0, %ymm0   // += x[4g..4g+3]
    vmovupd %ymm0, (%r13, %r15)          // x[4g..4g+3] = result

    incq    %rdi
    jmp     .s2_outer

.s2_tail:
    movq    %rbx, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jle     .s2_done

    movq    %rbx, %rdx
    subq    %rax, %rdx              // rdx = 4*(n/4)
    movq    %rdx, %rdi

.s2_tail_outer:
    cmpq    %rdi, %rbx
    jge     .s2_done

    movq    %rdi, %rax
    shlq    $3, %rax
    leaq    (%r12, %rax), %rax      // rax = A[0][i]
    leaq    (%r14), %rsi            // rsi = y
    xorq    %rcx, %rcx              // j = 0
    xorpd   %xmm0, %xmm0

.s2_tail_inner:
    cmpq    %rcx, %rbx
    jge     .s2_tail_acc
    vmovsd  (%rax), %xmm1           // A[j][i]
    vmulsd  (%rsi), %xmm1, %xmm1   // * y[j]
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    %r11, %rax
    addq    $8, %rsi
    incq    %rcx
    jmp     .s2_tail_inner

.s2_tail_acc:
    vmulsd  -72(%rbp), %xmm0, %xmm0   // * beta
    movq    %rdi, %rax
    shlq    $3, %rax
    vaddsd  (%r10, %rax), %xmm0, %xmm0 // + z[i]
    vaddsd  (%r13, %rax), %xmm0, %xmm0 // + x[i]
    movsd   %xmm0, (%r13, %rax)

    incq    %rdi
    jmp     .s2_tail_outer
.s2_done:

    // ============================================================
    // STEP 3: w[i] += alpha * (A * x)[i]
    // ============================================================
    movq    16(%rbp), %r13          // r13 = w
    movq    24(%rbp), %r14          // r14 = x

    leaq    (%r12), %rax            // rax = A
    xorq    %rdi, %rdi              // i = 0

.s3_outer:
    cmpq    %rdi, %rbx
    jge     .s3_done

    vpxor   %ymm0, %ymm0, %ymm0
    leaq    (%r14), %rsi            // rsi = x
    movq    %rbx, %rcx
    shrq    $2, %rcx

.s3_inner:
    testq   %rcx, %rcx
    jle     .s3_tail
    vmovupd (%rax), %ymm1           // A[i][j..j+3]
    vmovupd (%rsi), %ymm2           // x[j..j+3]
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
    vmulsd  (%rsi), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rax
    addq    $8, %rsi
    decq    %rcx
    jmp     .s3_tail_loop

.s3_hsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vshufpd $1, %xmm0, %xmm0, %xmm0
    vaddpd  %xmm0, %xmm0, %xmm0
    vmulsd  -64(%rbp), %xmm0, %xmm0 // * alpha
    movq    %rdi, %r15
    shlq    $3, %r15
    vaddsd  (%r13, %r15), %xmm0, %xmm0 // + w[i]
    movsd   %xmm0, (%r13, %r15)

    incq    %rdi
    jmp     .s3_outer
.s3_done:

    vzeroupper
    addq    $32, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
