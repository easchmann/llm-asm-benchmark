    .file   "gemver.S"
    .text
    .globl  gemver
    .type   gemver, @function

gemver:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %rbx
    subq    $16, %rsp

    movsd   %xmm0, -8(%rsp)
    movsd   %xmm1, -16(%rsp)

    movq    64(%rsp), %r12
    movq    72(%rsp), %r13
    movq    80(%rsp), %r14
    movq    88(%rsp), %r15

    movq    %rdi, %r10

    cmpq    $0, %r10
    je      .Ldone

    # Step 1: A[i][j] <- A[i][j] + u1[i] * v1[j] + u2[i] * v2[j]
    xorq    %rax, %rax

.Ls1_i:
    cmpq    %r10, %rax
    jge     .Ls1_done

    movq    %rax, %rbx
    shlq    $3, %rbx
    movsd   (%rdx, %rbx), %xmm2
    movsd   (%r8, %rbx), %xmm3

    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3

    movq    %rax, %rbx
    imulq   %r10, %rbx
    shlq    $8, %rbx
    leaq    (%rsi, %rbx), %r11

    xorq    %rbx, %rbx

.Ls1_j:
    movq    %r10, %rax
    subq    %rbx, %rax
    cmpq    $4, %rax
    jb      .Ls1_j_tail

    movq    %rbx, %rax
    shlq    $3, %rax
    vmovupd (%rdx, %rax), %ymm4
    vmovupd (%r9, %rax), %ymm5

    vmulpd  %ymm2, %ymm4, %ymm6
    vmulpd  %ymm3, %ymm5, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm6

    leaq    (%r11, %rax), %rax
    vmovupd (%rax), %ymm8
    vaddpd  %ymm8, %ymm6, %ymm8
    vmovupd %ymm8, (%rax)

    addq    $4, %rbx
    jmp     .Ls1_j

.Ls1_j_tail:
    movq    %rbx, %rax
    shlq    $3, %rax
    movsd   (%rdx, %rax), %xmm4
    movsd   (%r9, %rax), %xmm5

    vmulsd  %xmm2, %xmm4, %xmm6
    vmulsd  %xmm3, %xmm5, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm6

    leaq    (%r11, %rax), %rax
    movsd   (%rax), %xmm8
    vaddsd  %xmm8, %xmm6, %xmm8
    movsd   %xmm8, (%rax)

    addq    $1, %rbx
    jmp     .Ls1_j

.Ls1_next_i:
    addq    $1, %rax
    jmp     .Ls1_i

.Ls1_done:

    # Step 2: x[i] <- x[i] + beta * sum_j A[j][i] * y[j]
    movsd   -16(%rsp), %xmm0

    xorq    %rax, %rax

.Ls2_i:
    cmpq    %r10, %rax
    jge     .Ls2_done

    xorpd   %xmm1, %xmm1
    xorq    %rbx, %rbx

.Ls2_j:
    cmpq    %r10, %rbx
    jge     .Ls2_next_i

    movq    %rbx, %r11
    imulq   %r10, %r11
    addq    %rax, %r11
    shlq    $3, %r11
    movsd   (%rsi, %r11), %xmm2

    movq    %rbx, %r11
    shlq    $3, %r11
    movsd   (%r14, %r11), %xmm3

    vmulsd  %xmm2, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

    addq    $1, %rbx
    jmp     .Ls2_j

.Ls2_next_i:
    vmulsd  %xmm0, %xmm1, %xmm1

    movq    %rax, %rbx
    shlq    $3, %rbx
    movsd   (%r13, %rbx), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm2
    movsd   %xmm2, (%r13, %rbx)

    addq    $1, %rax
    jmp     .Ls2_i

.Ls2_done:

    # Step 3: x[i] <- x[i] + z[i]
    xorq    %rax, %rax

.Ls3_i:
    cmpq    %r10, %rax
    jge     .Ls3_done

    movq    %rax, %rbx
    shlq    $3, %rbx
    movsd   (%r15, %rbx), %xmm2
    movsd   (%r13, %rbx), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm3
    movsd   %xmm3, (%r13, %rbx)

    addq    $1, %rax
    jmp     .Ls3_i

.Ls3_done:

    # Step 4: w[i] <- w[i] + alpha * sum_j A[i][j] * x[j]
    movsd   -8(%rsp), %xmm0

    xorq    %rax, %rax

.Ls4_i:
    cmpq    %r10, %rax
    jge     .Ls4_done

    movq    %rax, %rbx
    imulq   %r10, %rbx
    shlq    $8, %rbx
    leaq    (%rsi, %rbx), %r11

    xorpd   %xmm1, %xmm1
    xorq    %rbx, %rbx

.Ls4_j:
    movq    %r10, %rax
    subq    %rbx, %rax
    cmpq    $4, %rax
    jb      .Ls4_j_tail

    movq    %rbx, %rax
    shlq    $3, %rax
    vmovupd (%r11, %rax), %ymm2
    vmovupd (%r13, %rax), %ymm3

    vmulpd  %ymm2, %ymm3, %ymm4

    vextractf128 $0, %ymm4, %xmm5
    vextractf128 $1, %ymm4, %xmm6
    vaddpd  %xmm5, %xmm6, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1

    addq    $4, %rbx
    jmp     .Ls4_j

.Ls4_j_tail:
    movq    %rbx, %rax
    shlq    $3, %rax
    movsd   (%r11, %rax), %xmm2
    movsd   (%r13, %rax), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

    addq    $1, %rbx
    jmp     .Ls4_j

.Ls4_next_i:
    vmulsd  %xmm0, %xmm1, %xmm1

    movq    %rax, %rbx
    shlq    $3, %rbx
    movsd   (%r12, %rbx), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm2
    movsd   %xmm2, (%r12, %rbx)

    addq    $1, %rax
    jmp     .Ls4_i

.Ls4_done:

.Ldone:
    addq    $16, %rsp
    popq    %rbx
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size gemver, .-gemver
