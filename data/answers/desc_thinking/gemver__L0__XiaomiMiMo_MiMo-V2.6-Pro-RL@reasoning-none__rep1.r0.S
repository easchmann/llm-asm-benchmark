    .text
    .globals_placeholder:
    .globl gemver
    .type gemver, @function
gemver:
    // SysV args: rdi=n, rsi=alpha(bits), rdx=beta(bits), rcx=A,
    //            r8=u1, r9=v1
    // Stack: 8=u2, 16=v2, 24=w, 32=x, 40=y, 48=z
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // After 6 pushes, stack args:
    // 56=u2, 64=v2, 72=w, 80=x, 88=y, 96=z

    movq    %rdi, %r12          // n
    movq    %rcx, %r13          // A
    movq    %r8,  %r14          // u1
    movq    %r9,  %r15          // v1

    vmovq   %rsi, %xmm12        // alpha
    vmovq   %rdx, %xmm13        // beta

    movq    56(%rsp), %r8       // u2
    movq    64(%rsp), %r9       // v2

    // ==================================
    // Loop 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    // ==================================
    xorq    %rax, %rax          // i
.L1_o:
    cmpq    %r12, %rax
    jge     .L1_d

    movq    %rax, %rdx
    imulq   %r12, %rdx
    leaq    (%r13, %rdx, 8), %rbp       // A + i*n

    vbroadcastsd (%r14, %rax, 8), %ymm20 // u1[i]
    vbroadcastsd (%r8,  %rax, 8), %ymm21 // u2[i]

    xorq    %rcx, %rcx                  // j
.L1_i:
    movq    %r12, %rbx
    subq    %rcx, %rbx
    cmpq    $4, %rbx
    jl      .L1_s

    vmovupd (%rbp, %rcx, 8), %ymm0
    vmovupd (%r15, %rcx, 8), %ymm2       // v1[j..]
    vmovupd (%r9,  %rcx, 8), %ymm3       // v2[j..]
    vmulpd  %ymm2, %ymm20, %ymm4
    vmulpd  %ymm3, %ymm21, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp, %rcx, 8)

    addq    $4, %rcx
    jmp     .L1_i

.L1_s:
    testq   %rbx, %rbx
    jz      .L1_n
    vmovsd  (%r14, %rax, 8), %xmm22
    vmovsd  (%r8,  %rax, 8), %xmm23
.L1_sl:
    vmovsd  (%rbp, %rcx, 8), %xmm0
    vmovsd  (%r15, %rcx, 8), %xmm2
    vmovsd  (%r9,  %rcx, 8), %xmm3
    vmulsd  %xmm2, %xmm22, %xmm4
    vmulsd  %xmm3, %xmm23, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp, %rcx, 8)
    incq    %rcx
    decq    %rbx
    jnz     .L1_sl
.L1_n:
    incq    %rax
    jmp     .L1_o
.L1_d:

    // ==================================
    // Loop 2: x[i] += beta * A[j*n+i] * y[j]
    // Reorder: for j: s=beta*y[j]; for i: x[i] += s*A[j*n+i]
    // ==================================
    movq    80(%rsp), %r10              // x
    movq    88(%rsp), %r11              // y

    xorq    %rax, %rax                  // j
.L2_o:
    cmpq    %r12, %rax
    jge     .L2_d

    vmovsd  (%r11, %rax, 8), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm20       // scale

    movq    %rax, %rdx
    imulq   %r12, %rdx
    leaq    (%r13, %rdx, 8), %rbp       // A + j*n

    vbroadcastsd %xmm20, %ymm21

    xorq    %rcx, %rcx                  // i
.L2_i:
    movq    %r12, %rbx
    subq    %rcx, %rbx
    cmpq    $4, %rbx
    jl      .L2_s

    vmovupd (%r10, %rcx, 8), %ymm0
    vmovupd (%rbp, %rcx, 8), %ymm1
    vmulpd  %ymm1, %ymm21, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r10, %rcx, 8)

    addq    $4, %rcx
    jmp     .L2_i

.L2_s:
    testq   %rbx, %rbx
    jz      .L2_n
.L2_sl:
    vmovsd  (%r10, %rcx, 8), %xmm0
    vmovsd  (%rbp, %rcx, 8), %xmm1
    vmulsd  %xmm20, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10, %rcx, 8)
    incq    %rcx
    decq    %rbx
    jnz     .L2_sl
.L2_n:
    incq    %rax
    jmp     .L2_o
.L2_d:

    // ==================================
    // Loop 3: x[i] += z[i]
    // ==================================
    movq    96(%rsp), %r11              // z
    xorq    %rax, %rax
.L3_i:
    movq    %r12, %rbx
    subq    %rax, %rbx
    cmpq    $4, %rbx
    jl      .L3_s
    vmovupd (%r10, %rax, 8), %ymm0
    vmovupd (%r11, %rax, 8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r10, %rax, 8)
    addq    $4, %rax
    jmp     .L3_i
.L3_s:
    testq   %rbx, %rbx
    jz      .L3_d
.L3_sl:
    vmovsd  (%r10, %rax, 8), %xmm0
    vmovsd  (%r11, %rax, 8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10, %rax, 8)
    incq    %rax
    decq    %rbx
    jnz     .L3_sl
.L3_d:

    // ==================================
    // Loop 4: w[i] += alpha * A[i*n+j] * x[j]  (accumulate dot then scale)
    // ==================================
    movq    72(%rsp), %r11              // w

    xorq    %rax, %rax                  // i
.L4_o:
    cmpq    %r12, %rax
    jge     .L4_d

    movq    %rax, %rdx
    imulq   %r12, %rdx
    leaq    (%r13, %rdx, 8), %rbp       // A + i*n

    vxorpd  %xmm22, %xmm22, %xmm22      // acc = 0

    xorq    %rcx, %rcx                  // j
.L4_i:
    movq    %r12, %rbx
    subq    %rcx, %rbx
    cmpq    $4, %rbx
    jl      .L4_s

    vmovupd (%rbp, %rcx, 8), %ymm0
    vmovupd (%r10, %rcx, 8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm2

    // horizontal sum of 4 doubles in ymm2 into acc
    vextractf128 $0, %ymm2, %xmm3
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm5         // 2 sums
    vmovhlps %xmm5, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm7         // sum of 4
    vaddsd  %xmm7, %xmm22, %xmm22

    addq    $4, %rcx
    jmp     .L4_i

.L4_s:
    testq   %rbx, %rbx
    jz      .L4_st
.L4_sl:
    vmovsd  (%rbp, %rcx, 8), %xmm0
    vmovsd  (%r10, %rcx, 8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm22, %xmm22
    incq    %rcx
    decq    %rbx
    jnz     .L4_sl

.L4_st:
    vmovsd  (%r11, %rax, 8), %xmm0     // w[i]
    vmulsd  %xmm12, %xmm22, %xmm2      // alpha * sum
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11, %rax, 8)

    incq    %rax
    jmp     .L4_o
.L4_d:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size gemver, .-gemver
