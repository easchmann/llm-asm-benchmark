    .text
    .globl gemver
    .type gemver, @function
# rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
# stack: w, x, y, z
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    40(%rsp), %r10          # w
    movq    48(%rsp), %r11          # x
    movq    56(%rsp), %rax          # y
    movq    %rsi, %r14              # save A base

    vbroadcastsd %xmm0, %ymm14      # alpha
    movq    %rdi, %r13
    andq    $-4, %r13               # n rounded down to multiple of 4

    # ---- Phase 1: update A, accumulate x += (beta*y[i]) * A[i][:] ----
    xorq    %r12, %r12              # i
.Lrow1:
    vbroadcastsd (%rdx,%r12,8), %ymm2       # u1[i]
    vbroadcastsd (%r8,%r12,8), %ymm3        # u2[i]
    vmulsd  (%rax,%r12,8), %xmm1, %xmm4     # beta*y[i]
    vbroadcastsd %xmm4, %ymm4
    xorq    %rbx, %rbx              # j
    cmpq    %r13, %rbx
    jge     .Ltail1
.Lvec1:
    vmulpd  (%rcx,%rbx,8), %ymm2, %ymm5     # u1*v1
    vaddpd  (%rsi,%rbx,8), %ymm5, %ymm5     # A + u1*v1
    vmulpd  (%r9,%rbx,8), %ymm3, %ymm6      # u2*v2
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rsi,%rbx,8)
    vmulpd  %ymm4, %ymm5, %ymm6
    vaddpd  (%r11,%rbx,8), %ymm6, %ymm6
    vmovupd %ymm6, (%r11,%rbx,8)
    addq    $4, %rbx
    cmpq    %r13, %rbx
    jl      .Lvec1
.Ltail1:
    cmpq    %rdi, %rbx
    jge     .Lrowend1
.Lscal1:
    vmulsd  (%rcx,%rbx,8), %xmm2, %xmm5
    vaddsd  (%rsi,%rbx,8), %xmm5, %xmm5
    vmulsd  (%r9,%rbx,8), %xmm3, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%rsi,%rbx,8)
    vmulsd  %xmm4, %xmm5, %xmm6
    vaddsd  (%r11,%rbx,8), %xmm6, %xmm6
    vmovsd  %xmm6, (%r11,%rbx,8)
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Lscal1
.Lrowend1:
    leaq    (%rsi,%rdi,8), %rsi
    incq    %r12
    cmpq    %rdi, %r12
    jl      .Lrow1

    # ---- x += z ----
    movq    64(%rsp), %rax          # z
    xorq    %rbx, %rbx
    cmpq    %r13, %rbx
    jge     .Lztail
.Lzvec:
    vmovupd (%r11,%rbx,8), %ymm5
    vaddpd  (%rax,%rbx,8), %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%rbx,8)
    addq    $4, %rbx
    cmpq    %r13, %rbx
    jl      .Lzvec
.Lztail:
    cmpq    %rdi, %rbx
    jge     .Lzend
.Lzscal:
    vmovsd  (%r11,%rbx,8), %xmm5
    vaddsd  (%rax,%rbx,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r11,%rbx,8)
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Lzscal
.Lzend:

    # ---- Phase 2: w[i] += alpha * dot(A[i], x) ----
    movq    %r14, %rsi
    xorq    %r12, %r12
.Lrow2:
    vxorpd  %ymm5, %ymm5, %ymm5
    xorq    %rbx, %rbx
    cmpq    %r13, %rbx
    jge     .Lred2
.Lvec2:
    vmovupd (%rsi,%rbx,8), %ymm6
    vmulpd  (%r11,%rbx,8), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    addq    $4, %rbx
    cmpq    %r13, %rbx
    jl      .Lvec2
.Lred2:
    vextractf128 $1, %ymm5, %xmm6
    vaddpd  %xmm6, %xmm5, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    cmpq    %rdi, %rbx
    jge     .Lrowend2
.Lscal2:
    vmovsd  (%rsi,%rbx,8), %xmm6
    vmulsd  (%r11,%rbx,8), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Lscal2
.Lrowend2:
    vmulsd  %xmm14, %xmm5, %xmm5
    vaddsd  (%r10,%r12,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r10,%r12,8)
    leaq    (%rsi,%rdi,8), %rsi
    incq    %r12
    cmpq    %rdi, %r12
    jl      .Lrow2

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
