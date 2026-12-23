.globl gemver
.text

gemver:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp

    movq  48(%rsp), %r10    # w
    movq  56(%rsp), %r11    # x
    movq  64(%rsp), %rbx    # y
    movq  72(%rsp), %r12    # z

    movq  %rdi, %r14        # n
    movq  %r14, %r15
    andq  $-4, %r15         # n & ~3

    # save alpha and beta
    vmovapd %xmm0, %xmm14   # alpha
    vmovapd %xmm1, %xmm15   # beta

    # Save v1 and v2
    movq  %rcx, %r13        # v1
    movq  %r9,  %rcx        # v2

    # === STEP 1 ===
    xorl  %ebx, %ebx        # row
.L1_row:
    cmpq  %r14, %rbx
    jge   .L1_done
    movq  %rbx, %rax
    imulq %r14, %rax
    leaq  (%rsi,%rax,8), %r9   # &A[row][0]

    movsd (%rdx,%rbx,8), %xmm8
    vbroadcastsd %xmm8, %ymm8
    movsd (%r8,%rbx,8), %xmm9
    vbroadcastsd %xmm9, %ymm9

    xorl  %eax, %eax
.L1_col_vec:
    cmpq  %r15, %rax
    jge   .L1_col_tail
    vmovupd (%r9,%rax,8), %ymm0
    vmovupd (%r13,%rax,8), %ymm1
    vmovupd (%rcx,%rax,8), %ymm2
    vmulpd %ymm8, %ymm1, %ymm3
    vmulpd %ymm9, %ymm2, %ymm4
    vaddpd %ymm0, %ymm3, %ymm5
    vaddpd %ymm4, %ymm5, %ymm6
    vmovupd %ymm6, (%r9,%rax,8)
    addq   $4, %rax
    jmp    .L1_col_vec
.L1_col_tail:
    cmpq  %r14, %rax
    jge   .L1_col_done
    movsd  (%r9,%rax,8), %xmm0
    movsd  (%r13,%rax,8), %xmm1
    mulsd  %xmm8, %xmm1
    addsd  %xmm1, %xmm0
    movsd  (%rcx,%rax,8), %xmm2
    mulsd  %xmm9, %xmm2
    addsd  %xmm2, %xmm0
    movsd  %xmm0, (%r9,%rax,8)
    incq   %rax
    jmp    .L1_col_tail
.L1_col_done:
    incq   %rbx
    jmp    .L1_row
.L1_done:

    # === STEP 2: x += beta * A^T y ===
    # reload y (rbx was used)
    movq  64(%rsp), %rbx
    movq  56(%rsp), %r11
    xorl  %r13d, %r13d
.L2_row:
    cmpq  %r14, %r13
    jge   .L2_done
    movq  %r13, %rax
    imulq %r14, %rax
    leaq  (%rsi,%rax,8), %r9
    movsd  (%rbx,%r13,8), %xmm8
    mulsd  %xmm15, %xmm8
    vbroadcastsd %xmm8, %ymm8
    xorl   %eax, %eax
.L2_col_vec:
    cmpq   %r15, %rax
    jge    .L2_col_tail
    vmovupd (%r9,%rax,8), %ymm2
    vmovupd (%r11,%rax,8), %ymm3
    vmulpd  %ymm8, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm5
    vmovupd %ymm5, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .L2_col_vec
.L2_col_tail:
    cmpq   %r14, %rax
    jge    .L2_col_done
    movsd  (%r9,%rax,8), %xmm2
    movsd  (%r11,%rax,8), %xmm3
    mulsd  %xmm8, %xmm2
    addsd  %xmm2, %xmm3
    movsd  %xmm3, (%r11,%rax,8)
    incq   %rax
    jmp    .L2_col_tail
.L2_col_done:
    incq   %r13
    jmp    .L2_row
.L2_done:

    # === STEP 3: x += z ===
    xorl  %eax, %eax
.L3_vec:
    cmpq  %r15, %rax
    jge   .L3_tail
    vmovupd (%r11,%rax,8), %ymm0
    vmovupd (%r12,%rax,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq   $4, %rax
    jmp    .L3_vec
.L3_tail:
    cmpq  %r14, %rax
    jge   .L3_done
    movsd  (%r11,%rax,8), %xmm0
    movsd  (%r12,%rax,8), %xmm1
    addsd  %xmm1, %xmm0
    movsd  %xmm0, (%r11,%rax,8)
    incq   %rax
    jmp    .L3_tail
.L3_done:

    # === STEP 4: w += alpha * A x ===
    xorl  %r13d, %r13d
.L4_row:
    cmpq  %r14, %r13
    jge   .L4_done
    movq  %r13, %rax
    imulq %r14, %rax
    leaq  (%rsi,%rax,8), %r9
    xorl  %eax, %eax
    vxorpd %ymm0, %ymm0, %ymm0
.L4_dot_vec:
    cmpq  %r15, %rax
    jge   .L4_dot_tail
    vmovupd (%r9,%rax,8), %ymm1
    vmovupd (%r11,%rax,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    addq   $4, %rax
    jmp    .L4_dot_vec
.L4_dot_tail:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    addsd  %xmm1, %xmm0
    cmpq   %r14, %rax
    jge    .L4_dot_done
.L4_dot_tail_scalar:
    movsd  (%r9,%rax,8), %xmm1
    movsd  (%r11,%rax,8), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0
    incq   %rax
    cmpq   %r14, %rax
    jl     .L4_dot_tail_scalar
.L4_dot_done:
    # w[row] += alpha * dot
    mulsd  %xmm14, %xmm0
    movsd  (%r10,%r13,8), %xmm1
    addsd  %xmm1, %xmm0
    movsd  %xmm0, (%r10,%r13,8)
    incq   %r13
    jmp    .L4_row
.L4_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
