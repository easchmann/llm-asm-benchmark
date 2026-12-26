# gemver.S
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# SysV AMD64 ABI:
#   rdi = n
#   xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
#   stack: 8(%rsp)=w, 16(%rsp)=x, 24(%rsp)=y, 32(%rsp)=z  (at entry)

    .text
    .globl gemver
    .type gemver,@function
gemver:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    # 6 pushes -> 48 bytes; stack args shift by +48
    mov 56(%rsp), %r10        # w
    mov 64(%rsp), %r11        # x
    mov 72(%rsp), %rbp        # y
    mov 80(%rsp), %rbx        # z

    vbroadcastsd %xmm0, %ymm14   # alpha broadcast
    vbroadcastsd %xmm1, %ymm15   # beta broadcast

    mov %rdi, %r15
    and $-4, %r15             # r15 = n rounded down to multiple of 4

    #------------------------------------------------------
    # Step 1: A = A + u1*v1^T + u2*v2^T
    #------------------------------------------------------
    xor %r13, %r13
.L1_outer:
    cmp %rdi, %r13
    jge .L1_done
    mov %r13, %rax
    imul %rdi, %rax
    shl $3, %rax
    lea (%rsi,%rax), %r12         # row pointer into A
    vbroadcastsd (%rdx,%r13,8), %ymm2   # u1[i]
    vbroadcastsd (%r8,%r13,8), %ymm3    # u2[i]
    xor %r14, %r14
.L1_vec:
    cmp %r15, %r14
    jge .L1_tail
    vmovupd (%rcx,%r14,8), %ymm4
    vmovupd (%r9,%r14,8), %ymm5
    vmulpd %ymm2, %ymm4, %ymm4
    vmulpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm4, %ymm5, %ymm4
    vmovupd (%r12,%r14,8), %ymm6
    vaddpd %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%r12,%r14,8)
    add $4, %r14
    jmp .L1_vec
.L1_tail:
    cmp %rdi, %r14
    jge .L1_next
    vmovsd (%rcx,%r14,8), %xmm4
    vmovsd (%r9,%r14,8), %xmm5
    vmulsd %xmm2, %xmm4, %xmm4
    vmulsd %xmm3, %xmm5, %xmm5
    vaddsd %xmm4, %xmm5, %xmm4
    vmovsd (%r12,%r14,8), %xmm6
    vaddsd %xmm4, %xmm6, %xmm6
    vmovsd %xmm6, (%r12,%r14,8)
    inc %r14
    jmp .L1_tail
.L1_next:
    inc %r13
    jmp .L1_outer
.L1_done:

    #------------------------------------------------------
    # Step 2a: x = x + z
    #------------------------------------------------------
    xor %r13, %r13
.L2a_vec:
    cmp %r15, %r13
    jge .L2a_tail
    vmovupd (%r11,%r13,8), %ymm0
    vmovupd (%rbx,%r13,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%r11,%r13,8)
    add $4, %r13
    jmp .L2a_vec
.L2a_tail:
    cmp %rdi, %r13
    jge .L2a_done
    vmovsd (%r11,%r13,8), %xmm0
    vmovsd (%rbx,%r13,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm0
    vmovsd %xmm0, (%r11,%r13,8)
    inc %r13
    jmp .L2a_tail
.L2a_done:

    #------------------------------------------------------
    # Step 2b: x = x + beta * A^T * y
    #------------------------------------------------------
    xor %r13, %r13
.L2b_outer:
    cmp %rdi, %r13
    jge .L2b_done
    mov %r13, %rax
    imul %rdi, %rax
    shl $3, %rax
    lea (%rsi,%rax), %r12
    vbroadcastsd (%rbp,%r13,8), %ymm2    # y[i]
    vmulpd %ymm15, %ymm2, %ymm2           # t = beta*y[i]
    xor %r14, %r14
.L2b_vec:
    cmp %r15, %r14
    jge .L2b_tail
    vmovupd (%r12,%r14,8), %ymm3
    vmovupd (%r11,%r14,8), %ymm4
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%r14,8)
    add $4, %r14
    jmp .L2b_vec
.L2b_tail:
    cmp %rdi, %r14
    jge .L2b_next
    vmovsd (%r12,%r14,8), %xmm3
    vmovsd (%r11,%r14,8), %xmm4
    vmulsd %xmm2, %xmm3, %xmm3
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%r11,%r14,8)
    inc %r14
    jmp .L2b_tail
.L2b_next:
    inc %r13
    jmp .L2b_outer
.L2b_done:

    #------------------------------------------------------
    # Step 3: w = w + alpha * A * x
    #------------------------------------------------------
    xor %r13, %r13
.L3_outer:
    cmp %rdi, %r13
    jge .L3_done
    mov %r13, %rax
    imul %rdi, %rax
    shl $3, %rax
    lea (%rsi,%rax), %r12
    vxorpd %ymm2, %ymm2, %ymm2
    xor %r14, %r14
.L3_vec:
    cmp %r15, %r14
    jge .L3_reduce
    vmovupd (%r12,%r14,8), %ymm3
    vmovupd (%r11,%r14,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    add $4, %r14
    jmp .L3_vec
.L3_reduce:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
.L3_tail:
    cmp %rdi, %r14
    jge .L3_final
    vmovsd (%r12,%r14,8), %xmm3
    vmovsd (%r11,%r14,8), %xmm4
    vmulsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    inc %r14
    jmp .L3_tail
.L3_final:
    vmulsd %xmm14, %xmm2, %xmm2
    vmovsd (%r10,%r13,8), %xmm3
    vaddsd %xmm2, %xmm3, %xmm2
    vmovsd %xmm2, (%r10,%r13,8)
    inc %r13
    jmp .L3_outer
.L3_done:

    vzeroupper
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size gemver, .-gemver
