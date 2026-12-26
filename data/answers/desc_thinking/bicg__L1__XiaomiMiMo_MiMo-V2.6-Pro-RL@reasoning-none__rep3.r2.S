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
    xorq    %rax, %rax          # byte offset
    movq    %r12, %rcx
    cmpq    $4, %rcx
    jb      .Lzero_scalar
    movq    %rcx, %rdx
    shrq    $2, %rdx
    vpxor   %ymm0, %ymm0, %ymm0
    movq    %r15, %rdi
.Lzero_vec:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rdx
    jnz     .Lzero_vec
    andq    $3, %rcx
    jz      .Lzero_done
    movq    %r12, %rax
    subq    %rcx, %rax          # elements already zeroed
.Lzero_scalar:
    movq    %r12, %rcx
    subq    %rax, %rcx          # remaining count
.Lzero_loop:
    testq   %rcx, %rcx
    jz      .Lzero_done
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rax
    decq    %rcx
    jnz     .Lzero_loop
.Lzero_done:

    # ---- Main row loop ----
    xorq    %rdi, %rdi          # i (row)

.Lrow_loop:
    cmpq    %r13, %rdi
    jge     .Ldone

    movq    %rdi, %rax
    imulq   %r12, %rax
    leaq    (%r14,%rax,8), %rdx # &A[i][0]

    vbroadcastsd (%rbx,%rdi,8), %ymm5

    # --- q[i] = sum_j A[i][j]*p[j] ---
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorq    %rax, %rax
    movq    %r12, %r10
    shrq    $4, %r10
    testq   %r10, %r10
    jz      .Lq_tail_vec

.Lq_vec:
    vmovupd 0(%rdx,%rax,8), %ymm4
    vmovupd 0(%r9,%rax,8), %ymm6
    vfmadd231pd %ymm4, %ymm6, %ymm0

    vmovupd 32(%rdx,%rax,8), %ymm4
    vmovupd 32(%r9,%rax,8), %ymm6
    vfmadd231pd %ymm4, %ymm6, %ymm1

    vmovupd 64(%rdx,%rax,8), %ymm4
    vmovupd 64(%r9,%rax,8), %ymm6
    vfmadd231pd %ymm4, %ymm6, %ymm2

    vmovupd 96(%rdx,%rax,8), %ymm4
    vmovupd 96(%r9,%rax,8), %ymm6
    vfmadd231pd %ymm4, %ymm6, %ymm3

    addq    $16, %rax
    decq    %r10
    jnz     .Lq_vec

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

.Lq_tail_vec:
    movq    %r12, %r10
    subq    %rax, %r10
.Lq_tail4:
    cmpq    $4, %r10
    jb      .Lq_tail1
    vmovupd (%rdx,%rax,8), %ymm4
    vmovupd (%r9,%rax,8), %ymm6
    vfmadd231pd %ymm4, %ymm6, %ymm0
    addq    $4, %rax
    subq    $4, %r10
    jmp     .Lq_tail4

.Lq_tail1:
    testq   %r10, %r10
    jz      .Lq_reduce
    vmovsd  (%rdx,%rax,8), %xmm4
    vmovsd  (%r9,%rax,8), %xmm6
    vfmadd231sd %xmm4, %xmm6, %xmm0
    incq    %rax
    decq    %r10
    jmp     .Lq_tail1

.Lq_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rdi,8)

    # --- s[j] += r[i]*A[i][j] ---
    xorq    %rax, %rax
    movq    %r12, %r10
    shrq    $4, %r10

    testq   %r10, %r10
    jz      .Ls_tail_vec

.Ls_vec:
    vmovupd (%r15,%rax,8), %ymm0
    vmovupd (%rdx,%rax,8), %ymm4
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vmovupd %ymm0, (%r15,%rax,8)

    vmovupd 32(%r15,%rax,8), %ymm0
    vmovupd 32(%rdx,%rax,8), %ymm4
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vmovupd %ymm0, 32(%r15,%rax,8)

    vmovupd 64(%r15,%rax,8), %ymm0
    vmovupd 64(%rdx,%rax,8), %ymm4
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vmovupd %ymm0, 64(%r15,%rax,8)

    vmovupd 96(%r15,%rax,8), %ymm0
    vmovupd 96(%rdx,%rax,8), %ymm4
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vmovupd %ymm0, 96(%r15,%rax,8)

    addq    $16, %rax
    decq    %r10
    jnz     .Ls_vec

.Ls_tail_vec:
    movq    %r12, %r10
    subq    %rax, %r10
.Ls_tail4:
    cmpq    $4, %r10
    jb      .Ls_tail1
    vmovupd (%r15,%rax,8), %ymm0
    vmovupd (%rdx,%rax,8), %ymm4
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vmovupd %ymm0, (%r15,%rax,8)
    addq    $4, %rax
    subq    $4, %r10
    jmp     .Ls_tail4

.Ls_tail1:
    testq   %r10, %r10
    jz      .Lnext_row
    vmovsd  (%r15,%rax,8), %xmm0
    vmovsd  (%rdx,%rax,8), %xmm4
    vfmadd231sd %xmm4, %xmm5, %xmm0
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
