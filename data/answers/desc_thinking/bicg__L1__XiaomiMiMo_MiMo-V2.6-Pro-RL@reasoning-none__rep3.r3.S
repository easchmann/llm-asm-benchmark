    .text
    .globl bicg
    .type bicg, @function
bicg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, stack: r
    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = s
    # r8 = q, r9 = p stay
    movq    48(%rsp), %rbx      # rbx = r

    # ---- Zero out s[0..m-1] ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.Lzero_vec_head:
    movq    %r12, %rcx
    subq    %rax, %rcx          # remaining
    cmpq    $4, %rcx
    jb      .Lzero_scalar
    vmovupd %ymm0, (%r15,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vec_head
.Lzero_scalar:
    testq   %rcx, %rcx
    jz      .Lzero_done
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rax
    decq    %rcx
    jmp     .Lzero_scalar
.Lzero_done:

    # ---- Main row loop ----
    xorq    %rdi, %rdi          # i (row)
.Lrow_loop:
    cmpq    %r13, %rdi
    jge     .Ldone

    movq    %rdi, %rax
    imulq   %r12, %rax
    leaq    (%r14,%rax,8), %rdx # &A[i][0]

    vbroadcastsd (%rbx,%rdi,8), %ymm5   # ymm5 = r[i] across 4 lanes

    # --- q[i] = sum_j A[i][j]*p[j] ---
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %xmm8, %xmm8, %xmm8         # scalar residual accumulator

    xorq    %rax, %rax
    movq    %r12, %r10
    shrq    $4, %r10
    testq   %r10, %r10
    jz      .Lq_tail_setup

.Lq_vec:
    vmovupd  0(%rdx,%rax,8), %ymm4
    vmovupd  0(%r9,%rax,8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0

    vmovupd 32(%rdx,%rax,8), %ymm4
    vmovupd 32(%r9,%rax,8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1

    vmovupd 64(%rdx,%rax,8), %ymm4
    vmovupd 64(%r9,%rax,8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    vmovupd 96(%rdx,%rax,8), %ymm4
    vmovupd 96(%r9,%rax,8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3

    addq    $16, %rax
    decq    %r10
    jnz     .Lq_vec

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

.Lq_tail_setup:
    movq    %r12, %r10
    subq    %rax, %r10
.Lq_tail4:
    cmpq    $4, %r10
    jb      .Lq_tail1
    vmovupd (%rdx,%rax,8), %ymm4
    vmovupd (%r9,%rax,8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    addq    $4, %rax
    subq    $4, %r10
    jmp     .Lq_tail4

.Lq_tail1:
    testq   %r10, %r10
    jz      .Lq_reduce
    vmovsd  (%rdx,%rax,8), %xmm4
    vmovsd  (%r9,%rax,8), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm4
    vaddsd  %xmm4, %xmm8, %xmm8    # accumulate separately in xmm8
    incq    %rax
    decq    %r10
    jmp     .Lq_tail1

.Lq_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rdi,8)

    # --- s[j] += r[i]*A[i][j] ---
    xorq    %rax, %rax
    movq    %r12, %r10
    shrq    $4, %r10
    testq   %r10, %r10
    jz      .Ls_tail_setup

.Ls_vec:
    vmovupd  0(%r15,%rax,8), %ymm0
    vmovupd  0(%rdx,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0,  0(%r15,%rax,8)

    vmovupd 32(%r15,%rax,8), %ymm0
    vmovupd 32(%rdx,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, 32(%r15,%rax,8)

    vmovupd 64(%r15,%rax,8), %ymm0
    vmovupd 64(%rdx,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, 64(%r15,%rax,8)

    vmovupd 96(%r15,%rax,8), %ymm0
    vmovupd 96(%rdx,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, 96(%r15,%rax,8)

    addq    $16, %rax
    decq    %r10
    jnz     .Ls_vec

.Ls_tail_setup:
    movq    %r12, %r10
    subq    %rax, %r10
.Ls_tail4:
    cmpq    $4, %r10
    jb      .Ls_tail1
    vmovupd (%r15,%rax,8), %ymm0
    vmovupd (%rdx,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%rax,8)
    addq    $4, %rax
    subq    $4, %r10
    jmp     .Ls_tail4

.Ls_tail1:
    testq   %r10, %r10
    jz      .Lnext_row
    vmovsd  (%r15,%rax,8), %xmm0
    vmovsd  (%rdx,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm5, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rax
    decq    %r10
    jmp     .Ls_tail1

.Lnext_row:
    incq    %rdi
    jmp     .Lrow_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size bicg, .-bicg
