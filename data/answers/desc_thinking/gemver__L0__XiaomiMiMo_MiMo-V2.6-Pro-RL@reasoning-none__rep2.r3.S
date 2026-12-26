    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movsd   %xmm0, %xmm15
    movsd   %xmm1, %xmm14
    movq    %rdi, %r15
    movq    %rsi, %rbx

    movq    56(%rsp), %r10
    movq    64(%rsp), %r11
    movq    72(%rsp), %r12
    movq    80(%rsp), %r13

    /* Loop 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j] */
    xorq    %r14, %r14
.L1_i:
    cmpq    %r15, %r14
    jge     .L1_done
    movq    %r14, %rdi
    imulq   %r15, %rdi
    leaq    (%rbx, %rdi, 8), %rdi
    vbroadcastsd (%rdx, %r14, 8), %ymm3
    vbroadcastsd (%r8,  %r14, 8), %ymm4
    xorq    %rax, %rax
    movq    %r15, %rbp
    subq    $4, %rbp
.L1_vec:
    cmpq    %rbp, %rax
    jg      .L1_tail
    vmovupd (%rcx, %rax, 8), %ymm5
    vmulpd  %ymm5, %ymm3, %ymm5
    vmovupd (%r9,  %rax, 8), %ymm6
    vmulpd  %ymm6, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vaddpd  (%rdi, %rax, 8), %ymm5, %ymm5
    vmovupd %ymm5, (%rdi, %rax, 8)
    addq    $4, %rax
    jmp     .L1_vec
.L1_tail:
    cmpq    %r15, %rax
    jge     .L1_next
    movsd   (%rcx, %rax, 8), %xmm5
    mulsd   %xmm3, %xmm5
    movsd   (%r9,  %rax, 8), %xmm6
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm5
    addsd   (%rdi, %rax, 8), %xmm5
    movsd   %xmm5, (%rdi, %rax, 8)
    incq    %rax
    jmp     .L1_tail
.L1_next:
    incq    %r14
    jmp     .L1_i
.L1_done:

    /* Loop 2: x[i] += beta * sum_j A[j*n+i] * y[j] */
    xorq    %r14, %r14
.L2_i:
    cmpq    %r15, %r14
    jge     .L2_done
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax
.L2_j:
    cmpq    %r15, %rax
    jge     .L2_latch
    movq    %rax, %rdi
    imulq   %r15, %rdi
    addq    %r14, %rdi
    movsd   (%rbx, %rdi, 8), %xmm1
    movsd   (%r12, %rax, 8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rax
    jmp     .L2_j
.L2_latch:
    mulsd   %xmm14, %xmm0
    addsd   (%r11, %r14, 8), %xmm0
    movsd   %xmm0, (%r11, %r14, 8)
    incq    %r14
    jmp     .L2_i
.L2_done:

    /* Loop 3: x[i] += z[i] */
    xorq    %rax, %rax
    movq    %r15, %rdi
    andq    $-4, %rdi
.L3_vec:
    cmpq    %rdi, %rax
    jge     .L3_tail
    vmovupd (%r11, %rax, 8), %ymm0
    vaddpd  (%r13, %rax, 8), %ymm0, %ymm0
    vmovupd %ymm0, (%r11, %rax, 8)
    addq    $4, %rax
    jmp     .L3_vec
.L3_tail:
    cmpq    %r15, %rax
    jge     .L3_done
    movsd   (%r11, %rax, 8), %xmm0
    addsd   (%r13, %rax, 8), %xmm0
    movsd   %xmm0, (%r11, %rax, 8)
    incq    %rax
    jmp     .L3_tail
.L3_done:

    /* Loop 4: w[i] += alpha * sum_j A[i*n+j] * x[j] */
    xorq    %r14, %r14
.L4_i:
    cmpq    %r15, %r14
    jge     .L4_done
    movq    %r14, %rdi
    imulq   %r15, %rdi
    leaq    (%rbx, %rdi, 8), %rdi
    xorq    %rax, %rax
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r15, %rbp
    subq    $4, %rbp
.L4_vec:
    cmpq    %rbp, %rax
    jg      .L4_tail
    vmovupd (%rdi, %rax, 8), %ymm1
    vmovupd (%r11, %rax, 8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $4, %rax
    jmp     .L4_vec
.L4_tail:
    cmpq    %r15, %rax
    jge     .L4_hsum
    movsd   (%rdi, %rax, 8), %xmm1
    movsd   (%r11, %rax, 8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rax
    jmp     .L4_tail
.L4_hsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    mulsd   %xmm15, %xmm0
    addsd   (%r10, %r14, 8), %xmm0
    movsd   %xmm0, (%r10, %r14, 8)
    incq    %r14
    jmp     .L4_i
.L4_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemver, .-gemver
