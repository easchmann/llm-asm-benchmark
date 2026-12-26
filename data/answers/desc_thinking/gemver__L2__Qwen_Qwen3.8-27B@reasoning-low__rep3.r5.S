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
    subq    $16, %rsp

    // System V x86-64 calling convention:
    // rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1
    // [rbp+16]=u2, [rbp+24]=v2, [rbp+32]=w, [rbp+40]=x, [rbp+48]=y, [rbp+56]=z

    movq    %rdi, %rbx              // rbx = n
    movsd   %xmm0, -8(%rbp)         // alpha
    movsd   %xmm1, -16(%rbp)        // beta
    movq    %rsi, %r12              // r12 = A
    movq    %rdx, %r13              // r13 = u1
    movq    %rcx, %r14              // r14 = v1
    movq    16(%rbp), %r15          // r15 = u2 (arg 7, on stack)
    movq    24(%rbp), %r10          // r10 = v2 (arg 8, on stack)

    // r11 = n * 8 (row stride in bytes)
    movq    %rbx, %r11
    shlq    $3, %r11

    // ============================================================
    // STEP 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    // ============================================================
    leaq    (%r12), %rax            // rax = &A[0][0]
    xorq    %rdi, %rdi              // i = 0

.s1_outer:
    cmpq    %rdi, %rbx
    jge     .s1_done

    vbroadcastsd (%r13, %rdi, 8), %ymm6   // u1[i]
    vbroadcastsd (%r15, %rdi, 8), %ymm7   // u2[i]

    movq    %r14, %rsi            // rsi = &v1[0]
    movq    %r10, %rdx            // rdx = &v2[0]
    movq    %rbx, %rcx
    shrq    $2, %rcx              // n/4 vector iterations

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
    // rax already advanced 8n bytes in the loops (one full row)
    incq    %rdi
    jmp     .s1_outer
.s1_done:

    // ============================================================
    // STEP 2: x[i] += beta * (A^T * y)[i] + z[i]
    // ============================================================
    movq    40(%rbp), %r13          // r13 = x
    movq    48(%rbp), %r14          // r14 = y
    movq    56(%rbp), %r10          // r10 = z
    movsd   -16(%rbp), %xmm5        // beta
    vbroadcastsd %xmm5, %ymm5

    movq    %rbx, %rcx
    shrq    $2, %rcx                // n/4 groups of 4 outputs
    xorq    %rdi, %rdi              // g = 0

.s2_outer:
    cmpq    %rdi, %rcx
    jge     .s2_tail

    movq    %rdi, %r15
    shlq    $5, %r15                // r15 = g*32 bytes = 4g elements offset
    leaq    (%r12, %r15), %rax      // rax = &A[0][4g] (first row, col 4g)

    vpxor   %ymm0, %ymm0, %ymm0
    leaq    (%r14), %rsi            // rsi = &y[0]
    xorq    %rdx, %rdx              // j = 0

.s2_inner:
    cmpq    %rdx, %rbx
    jge     .s2_acc
    vmovupd (%rax), %ymm1           // A[j][4g..4g+3]
    vbroadcastsd (%rsi), %ymm2      // y[j]
    vfmadd132pd %ymm2, %ymm1, %ymm0  // acc += A[j][4g..4g+3] * y[j]
    addq    %r11, %rax
    addq    $8, %rsi
    incq    %rdx
    jmp     .s2_inner

.s2_acc:
    vmulpd  %ymm5, %ymm0, %ymm0           // beta * (A^T y)[4g..4g+3]
    vaddpd  (%r10, %r15), %ymm0, %ymm0   // += z[4g..4g+3]
    vaddpd  (%r13, %r15), %ymm0, %ymm0   // += x[4g..4g+3]
    vmovupd %ymm0, (%r13, %r15)          // store back

    incq    %rdi
    jmp     .s2_outer

.s2_tail:
    movq    %rbx, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jle     .s2_done

    movq    %rbx, %rdx
    subq    %rax, %rdx              // rdx = 4*(n/4), start of tail
    movq    %rdx, %rdi

.s2_tail_outer:
    cmpq    %rdi, %rbx
    jge     .s2_done

    movq    %rdi, %rax
    shlq    $3, %rax
    leaq    (%r12, %rax), %rax      // rax = &A[0][i]
    leaq    (%r14), %rsi            // rsi = &y[0]
    xorq    %rcx, %rcx              // j = 0
    xorpd   %xmm0, %xmm0

.s2_tail_inner:
    cmpq    %rcx, %rbx
    jge     .s2_tail_acc
    vmovsd  (%rax), %xmm1           // A[j][i]
    vmulsd  (%rsi), %xmm1, %xmm1   // A[j][i] * y[j]
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    %r11, %rax
    addq    $8, %rsi
    incq    %rcx
    jmp     .s2_tail_inner

.s2_tail_acc:
    vmulsd  -16(%rbp), %xmm0, %xmm0   // * beta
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
    movq    32(%rbp), %r13          // r13 = w
    movq    40(%rbp), %r14          // r14 = x

    leaq    (%r12), %rax            // rax = &A[0][0]
    xorq    %rdi, %rdi              // i = 0

.s3_outer:
    cmpq    %rdi, %rbx
    jge     .s3_done

    vpxor   %ymm0, %ymm0, %ymm0
    leaq    (%r14), %rsi            // rsi = &x[0]
    movq    %rbx, %rcx
    shrq    $2, %rcx

.s3_inner:
    testq   %rcx, %rcx
    jle     .s3_tail
    vmovupd (%rax), %ymm1           // A[i][j..j+3]
    vmovupd (%rsi), %ymm2           // x[j..j+3]
    vfmadd132pd %ymm2, %ymm1, %ymm0  // acc += A[i][j..j+3] * x[j..j+3]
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
    // Horizontal sum of 4 lanes in ymm0 (upper 128 is zero)
    vextractf128 $1, %ymm0, %xmm1      // xmm1 = upper 128 (zeros)
    vaddpd     %xmm1, %xmm0, %xmm0     // xmm0 = [a, b, c, d]
    vpshufd    $0x76, %xmm0, %xmm0, %xmm1  // xmm1 = [c, d, c, d]
    vaddpd     %xmm1, %xmm0, %xmm0     // [a+c, b+d, a+c, b+d]
    vshufpd    $1, %xmm0, %xmm0, %xmm1  // [b+d, a+c, a+c, b+d]
    vaddpd     %xmm1, %xmm0, %xmm0     // [a+b+c+d, ...]

    vmulsd  -8(%rbp), %xmm0, %xmm0 // * alpha
    movq    %rdi, %r15
    shlq    $3, %r15
    vaddsd  (%r13, %r15), %xmm0, %xmm0 // + w[i]
    movsd   %xmm0, (%r13, %r15)

    incq    %rdi
    jmp     .s3_outer
.s3_done:

    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
