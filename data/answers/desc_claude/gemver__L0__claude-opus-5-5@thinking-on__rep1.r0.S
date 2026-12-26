    .text
    .globl gemver
    .type gemver, @function
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
# rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
# stack: w, x, y, z
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    48(%rsp), %r10          # w
    movq    56(%rsp), %r11          # x
    movq    64(%rsp), %r12          # y
    movq    72(%rsp), %r13          # z

    movq    %rdi, %r15
    andq    $-4, %r15               # vector limit
    vbroadcastsd %xmm0, %ymm0       # alpha
    vbroadcastsd %xmm1, %ymm1       # beta

    # ---------- Loop 1: A += u1*v1' + u2*v2' ----------
    movq    %rsi, %r14              # row pointer
    xorl    %eax, %eax              # i
.L1i:
    vbroadcastsd (%rdx,%rax,8), %ymm2
    vbroadcastsd (%r8,%rax,8), %ymm3
    xorl    %ebx, %ebx              # j
    cmpq    %r15, %rbx
    jge     .L1tail
.L1v:
    vmulpd  (%rcx,%rbx,8), %ymm2, %ymm4
    vaddpd  (%r14,%rbx,8), %ymm4, %ymm4
    vmulpd  (%r9,%rbx,8), %ymm3, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rbx,8)
    addq    $4, %rbx
    cmpq    %r15, %rbx
    jl      .L1v
.L1tail:
    cmpq    %rdi, %rbx
    jge     .L1next
.L1s:
    vmulsd  (%rcx,%rbx,8), %xmm2, %xmm4
    vaddsd  (%r14,%rbx,8), %xmm4, %xmm4
    vmulsd  (%r9,%rbx,8), %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rbx,8)
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .L1s
.L1next:
    leaq    (%r14,%rdi,8), %r14
    incq    %rax
    cmpq    %rdi, %rax
    jl      .L1i

    # ---------- Loop 2: x[i] += beta*A[j][i]*y[j] ----------
    movq    %rsi, %r14
    xorl    %eax, %eax              # j
.L2j:
    vbroadcastsd (%r12,%rax,8), %ymm2   # y[j]
    xorl    %ebx, %ebx              # i
    cmpq    %r15, %rbx
    jge     .L2tail
.L2v:
    vmulpd  (%r14,%rbx,8), %ymm1, %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  (%r11,%rbx,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rbx,8)
    addq    $4, %rbx
    cmpq    %r15, %rbx
    jl      .L2v
.L2tail:
    cmpq    %rdi, %rbx
    jge     .L2next
.L2s:
    vmulsd  (%r14,%rbx,8), %xmm1, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r11,%rbx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rbx,8)
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .L2s
.L2next:
    leaq    (%r14,%rdi,8), %r14
    incq    %rax
    cmpq    %rdi, %rax
    jl      .L2j

    # ---------- Loop 3: x[i] += z[i] ----------
    xorl    %ebx, %ebx
    cmpq    %r15, %rbx
    jge     .L3tail
.L3v:
    vmovupd (%r11,%rbx,8), %ymm4
    vaddpd  (%r13,%rbx,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rbx,8)
    addq    $4, %rbx
    cmpq    %r15, %rbx
    jl      .L3v
.L3tail:
    cmpq    %rdi, %rbx
    jge     .L3done
.L3s:
    vmovsd  (%r11,%rbx,8), %xmm4
    vaddsd  (%r13,%rbx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rbx,8)
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .L3s
.L3done:

    # ---------- Loop 4: w[i] += alpha*A[i][j]*x[j] (sequential order) ----------
    movq    %rsi, %r14
    xorl    %eax, %eax              # i
.L4i:
    vmovsd  (%r10,%rax,8), %xmm4    # w[i]
    xorl    %ebx, %ebx
.L4j:
    vmulsd  (%r14,%rbx,8), %xmm0, %xmm5
    vmulsd  (%r11,%rbx,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .L4j
    vmovsd  %xmm4, (%r10,%rax,8)
    leaq    (%r14,%rdi,8), %r14
    incq    %rax
    cmpq    %rdi, %rax
    jl      .L4i

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
