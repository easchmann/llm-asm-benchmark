    .text
    .globl gemver
    .type gemver, @function
# rdi = n, xmm0 = alpha, xmm1 = beta
# rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
# stack: w, x, y, z
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13
    shlq    $3, %r13            # row bytes
    movq    %rdi, %rbx
    andq    $-4, %rbx           # n rounded down to multiple of 4

    # ---------- Step 1: A += u1 v1^T + u2 v2^T ----------
    xorq    %r14, %r14          # i
    movq    %rsi, %r15          # row pointer
.L1_row:
    vbroadcastsd (%rdx,%r14,8), %ymm2   # u1[i]
    vbroadcastsd (%r8,%r14,8), %ymm3    # u2[i]
    xorq    %rax, %rax
.L1_vec:
    cmpq    %rbx, %rax
    jge     .L1_tail
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm4
    vaddpd  (%r15,%rax,8), %ymm4, %ymm4
    vmulpd  (%r9,%rax,8), %ymm3, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r15,%rax,8)
    addq    $4, %rax
    jmp     .L1_vec
.L1_tail:
    cmpq    %rdi, %rax
    jge     .L1_next
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm4
    vaddsd  (%r15,%rax,8), %xmm4, %xmm4
    vmulsd  (%r9,%rax,8), %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r15,%rax,8)
    incq    %rax
    jmp     .L1_tail
.L1_next:
    addq    %r13, %r15
    incq    %r14
    cmpq    %rdi, %r14
    jl      .L1_row

    # ---------- Step 2: x += beta A^T y + z ----------
    movq    56(%rsp), %r10      # x
    movq    64(%rsp), %r11      # y
    movq    72(%rsp), %r12      # z
    vbroadcastsd %xmm1, %ymm6   # beta
    xorq    %r14, %r14          # j (row)
    movq    %rsi, %r15
.L2_row:
    vbroadcastsd (%r11,%r14,8), %ymm7   # y[j]
    xorq    %rax, %rax
.L2_vec:
    cmpq    %rbx, %rax
    jge     .L2_tail
    vmulpd  (%r15,%rax,8), %ymm6, %ymm4
    vmulpd  %ymm7, %ymm4, %ymm4
    vaddpd  (%r10,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r10,%rax,8)
    addq    $4, %rax
    jmp     .L2_vec
.L2_tail:
    cmpq    %rdi, %rax
    jge     .L2_next
    vmulsd  (%r15,%rax,8), %xmm6, %xmm4
    vmulsd  %xmm7, %xmm4, %xmm4
    vaddsd  (%r10,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r10,%rax,8)
    incq    %rax
    jmp     .L2_tail
.L2_next:
    addq    %r13, %r15
    incq    %r14
    cmpq    %rdi, %r14
    jl      .L2_row

    # x += z
    xorq    %rax, %rax
.L2z_vec:
    cmpq    %rbx, %rax
    jge     .L2z_tail
    vmovupd (%r10,%rax,8), %ymm4
    vaddpd  (%r12,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r10,%rax,8)
    addq    $4, %rax
    jmp     .L2z_vec
.L2z_tail:
    cmpq    %rdi, %rax
    jge     .L3_start
    vmovsd  (%r10,%rax,8), %xmm4
    vaddsd  (%r12,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r10,%rax,8)
    incq    %rax
    jmp     .L2z_tail

    # ---------- Step 3: w += alpha A x ----------
.L3_start:
    movq    48(%rsp), %rcx      # w
    xorq    %r14, %r14          # i
    movq    %rsi, %r15
.L3_row:
    vxorpd  %ymm4, %ymm4, %ymm4
    xorq    %rax, %rax
.L3_vec:
    cmpq    %rbx, %rax
    jge     .L3_hsum
    vmovupd (%r10,%rax,8), %ymm5
    vmulpd  (%r15,%rax,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    addq    $4, %rax
    jmp     .L3_vec
.L3_hsum:
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
.L3_tail:
    cmpq    %rdi, %rax
    jge     .L3_next
    vmovsd  (%r10,%rax,8), %xmm5
    vmulsd  (%r15,%rax,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    incq    %rax
    jmp     .L3_tail
.L3_next:
    vmulsd  %xmm0, %xmm4, %xmm4
    vaddsd  (%rcx,%r14,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%r14,8)
    addq    %r13, %r15
    incq    %r14
    cmpq    %rdi, %r14
    jl      .L3_row

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
