    .text
    .p2align 4
    .globl gemver
    .type gemver, @function
gemver:
    # n in %rdi, alpha in %xmm0, beta in %xmm1
    # A=%rsi u1=%rdx v1=%rcx u2=%r8 v2=%r9
    # stack args: w=8(%rsp), x=16(%rsp), y=24(%rsp), z=32(%rsp)

    movq    %rdi, %rax
    andq    $-4, %rax
    movq    %rax, -8(%rsp)          # n & ~3

    movq    8(%rsp), %rax
    movq    %rax, -16(%rsp)         # w
    movq    16(%rsp), %rax
    movq    %rax, -24(%rsp)         # x
    movq    24(%rsp), %rax
    movq    %rax, -32(%rsp)         # y
    movq    32(%rsp), %rax
    movq    %rax, -40(%rsp)         # z

    vmovsd  %xmm0, -48(%rsp)
    vbroadcastsd -48(%rsp), %ymm15  # alpha
    vmovsd  %xmm1, -56(%rsp)
    vbroadcastsd -56(%rsp), %ymm14  # beta

    # A = A + u1*v1^T + u2*v2^T
    movq    %rdi, %r10              # rows remaining
    movq    %rsi, %rax              # current row of A
.Lupd_rows:
    vbroadcastsd (%rdx), %ymm13     # u1[i]
    vbroadcastsd (%r8), %ymm12      # u2[i]
    xorl    %r11d, %r11d            # j
.Lupd_vec_chk:
    cmpq    -8(%rsp), %r11
    jae     .Lupd_tail_chk
    vmovupd (%rax,%r11,8), %ymm10   # A[i,j:j+3]
    vmovupd (%rcx,%r11,8), %ymm11   # v1
    vmulpd  %ymm11, %ymm13, %ymm11  # u1[i]*v1[j]
    vaddpd  %ymm11, %ymm10, %ymm10
    vmovupd (%r9,%r11,8), %ymm11    # v2
    vmulpd  %ymm11, %ymm12, %ymm11  # u2[i]*v2[j]
    vaddpd  %ymm11, %ymm10, %ymm10
    vmovupd %ymm10, (%rax,%r11,8)
    addq    $4, %r11
    jmp     .Lupd_vec_chk
.Lupd_tail_chk:
    cmpq    %rdi, %r11
    jae     .Lupd_next
.Lupd_tail:
    vmovsd  (%rax,%r11,8), %xmm10
    vmovsd  (%rcx,%r11,8), %xmm11
    vmulsd  %xmm11, %xmm13, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  (%r9,%r11,8), %xmm11
    vmulsd  %xmm11, %xmm12, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  %xmm10, (%rax,%r11,8)
    incq    %r11
    cmpq    %rdi, %r11
    jb      .Lupd_tail
.Lupd_next:
    addq    $8, %rdx
    addq    $8, %r8
    leaq    (%rax,%rdi,8), %rax
    decq    %r10
    jne     .Lupd_rows

    # x = x + beta*A^T*y, accumulated row-by-row over A; then x += z
    movq    -24(%rsp), %r11         # x
    movq    -32(%rsp), %rdx         # y
    movq    -40(%rsp), %rcx         # z
    movq    %rdi, %r10
    movq    %rsi, %rax
.Lx_rows:
    vbroadcastsd (%rdx), %ymm13     # y[row]
    xorl    %r9d, %r9d              # column
.Lx_vec_chk:
    cmpq    -8(%rsp), %r9
    jae     .Lx_tail_chk
    vmovupd (%rax,%r9,8), %ymm10    # A[row,col]
    vmulpd  %ymm14, %ymm10, %ymm10  # beta*A
    vmulpd  %ymm13, %ymm10, %ymm10  # * y[row]
    vmovupd (%r11,%r9,8), %ymm11
    vaddpd  %ymm10, %ymm11, %ymm11
    vmovupd %ymm11, (%r11,%r9,8)
    addq    $4, %r9
    jmp     .Lx_vec_chk
.Lx_tail_chk:
    cmpq    %rdi, %r9
    jae     .Lx_next
.Lx_tail:
    vmovsd  (%rax,%r9,8), %xmm10
    vmulsd  %xmm14, %xmm10, %xmm10
    vmulsd  %xmm13, %xmm10, %xmm10
    vmovsd  (%r11,%r9,8), %xmm11
    vaddsd  %xmm10, %xmm11, %xmm11
    vmovsd  %xmm11, (%r11,%r9,8)
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lx_tail
.Lx_next:
    addq    $8, %rdx
    leaq    (%rax,%rdi,8), %rax
    decq    %r10
    jne     .Lx_rows

    xorl    %r9d, %r9d
.Lxz_vec_chk:
    cmpq    -8(%rsp), %r9
    jae     .Lxz_tail_chk
    vmovupd (%r11,%r9,8), %ymm10
    vmovupd (%rcx,%r9,8), %ymm11
    vaddpd  %ymm11, %ymm10, %ymm10
    vmovupd %ymm10, (%r11,%r9,8)
    addq    $4, %r9
    jmp     .Lxz_vec_chk
.Lxz_tail_chk:
    cmpq    %rdi, %r9
    jae     .Lw_prep
.Lxz_tail:
    vmovsd  (%r11,%r9,8), %xmm10
    vmovsd  (%rcx,%r9,8), %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  %xmm10, (%r11,%r9,8)
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lxz_tail

    # w = w + alpha*A*x
.Lw_prep:
    movq    -16(%rsp), %r8          # current w
    movq    %rdi, %r10              # rows remaining
    movq    %rsi, %rax              # current row of A
.Lw_rows:
    vxorpd  %ymm12, %ymm12, %ymm12  # row dot accumulator
    xorl    %r9d, %r9d              # column
.Lw_vec_chk:
    cmpq    -8(%rsp), %r9
    jae     .Lw_reduce
    vmovupd (%rax,%r9,8), %ymm11    # A[row,col]
    vmovupd (%r11,%r9,8), %ymm10    # x[col]
    vmulpd  %ymm15, %ymm11, %ymm11  # alpha*A
    vmulpd  %ymm10, %ymm11, %ymm11  # * x
    vaddpd  %ymm11, %ymm12, %ymm12
    addq    $4, %r9
    jmp     .Lw_vec_chk
.Lw_reduce:
    vextractf128 $1, %ymm12, %xmm13
    vaddpd  %xmm13, %xmm12, %xmm12
    vpermilpd $1, %xmm12, %xmm13
    vaddsd  %xmm13, %xmm12, %xmm12
.Lw_tail_chk:
    cmpq    %rdi, %r9
    jae     .Lw_store
.Lw_tail:
    vmovsd  (%rax,%r9,8), %xmm11
    vmovsd  (%r11,%r9,8), %xmm10
    vmulsd  %xmm15, %xmm11, %xmm11
    vmulsd  %xmm10, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm12, %xmm12
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lw_tail
.Lw_store:
    vmovsd  (%r8), %xmm10
    vaddsd  %xmm12, %xmm10, %xmm10
    vmovsd  %xmm10, (%r8)
    addq    $8, %r8
    leaq    (%rax,%rdi,8), %rax
    decq    %r10
    jne     .Lw_rows

    vzeroupper
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
