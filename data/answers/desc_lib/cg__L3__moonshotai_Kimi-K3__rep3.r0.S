```asm
    .text
    .globl  cg
    .type   cg, @function

# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#   rdi = nx, rsi = ny, rdx = nz, rcx = iters, r8 = b, r9 = x
#   [rsp+8] = work
#
# work layout:  r = work[0..n), p = work[n..2n), Ap = work[2n..3n)
#
# Frame slots (after 6 pushes + sub $96):
#    0(%rsp)  nx
#    8(%rsp)  ny
#   16(%rsp)  nz
#   24(%rsp)  iters remaining
#   32(%rsp)  rho
#   40(%rsp)  Ap pointer
#   48(%rsp)  nynz * 8
#   56(%rsp)  nz * 8
#   64(%rsp)  alpha / beta
#
# Registers:
#   rbx = n = nx*ny*nz (elements)
#   rbp = nynz (elements)
#   r13 = x,  r14 = r,  r15 = p

cg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $96, %rsp

    movq    %rdi, 0(%rsp)           # nx
    movq    %rsi, 8(%rsp)           # ny
    movq    %rdx, 16(%rsp)          # nz
    movq    %rcx, 24(%rsp)          # iters

    movq    %r9,  %r13              # x
    movq    %r8,  %r12              # b

    movq    %rsi, %rax
    imulq   %rdx, %rax              # ny*nz
    movq    %rax, %rbp              # nynz (elements)
    imulq   %rdi, %rax              # nx*ny*nz
    movq    %rax, %rbx              # n (elements)

    leaq    0(,%rbp,8), %rax
    movq    %rax, 48(%rsp)          # nynz * 8
    leaq    0(,%rdx,8), %rax
    movq    %rax, 56(%rsp)          # nz * 8

    movq    152(%rsp), %r14         # work -> r
    leaq    (%r14,%rbx,8), %r15     # p
    leaq    (%r15,%rbx,8), %rax
    movq    %rax, 40(%rsp)          # Ap

    # ---- Ap = A * x ----
    movq    %r13, %rsi
    movq    40(%rsp), %rdi
    call    .Lapply

    # ---- r = b - Ap ; p = r ; rho = r.r ----
    movq    %r12, %rdx              # b
    movq    40(%rsp), %rsi          # Ap
    movq    %rbx, %rcx
    andq    $-4, %rcx
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm7, %xmm7, %xmm7
.Lir_v:
    cmpq    %rcx, %rax
    jge     .Lir_s
    vmovupd (%rdx,%rax,8), %ymm1
    vsubpd  (%rsi,%rax,8), %ymm1, %ymm1     # b - Ap
    vmovupd %ymm1, (%r14,%rax,8)            # r
    vmovupd %ymm1, (%r15,%rax,8)            # p
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Lir_v
.Lir_s:
    cmpq    %rbx, %rax
    jge     .Lir_h
    vmovsd  (%rdx,%rax,8), %xmm1
    vsubsd  (%rsi,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r14,%rax,8)
    vmovsd  %xmm1, (%r15,%rax,8)
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm7, %xmm7
    addq    $1, %rax
    jmp     .Lir_s
.Lir_h:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%rsp)                 # rho

    # ================= main CG loop =================
.Liter:
    movq    24(%rsp), %rax
    testq   %rax, %rax
    je      .Ldone
    decq    %rax
    movq    %rax, 24(%rsp)

    # Ap = A * p
    movq    %r15, %rsi
    movq    40(%rsp), %rdi
    call    .Lapply

    # pAp = p . Ap
    movq    %r15, %rdi
    movq    40(%rsp), %rsi
    movq    %rbx, %rdx
    call    .Ldot

    # alpha = rho / pAp
    vmovsd  32(%rsp), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 64(%rsp)
    vbroadcastsd 64(%rsp), %ymm15           # alpha

    # x += alpha*p ; r -= alpha*Ap ; newrho = r.r
    movq    %rbx, %rcx
    andq    $-4, %rcx
    xorl    %eax, %eax
    movq    40(%rsp), %rdi                  # Ap
    movq    %r15, %rsi                      # p
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm7, %xmm7, %xmm7
.Lup_v:
    cmpq    %rcx, %rax
    jge     .Lup_s
    vmovupd (%rsi,%rax,8), %ymm1            # p
    vmulpd  %ymm15, %ymm1, %ymm1            # alpha*p
    vaddpd  (%r13,%rax,8), %ymm1, %ymm2     # x + alpha*p
    vmovupd %ymm2, (%r13,%rax,8)
    vmovupd (%rdi,%rax,8), %ymm3            # Ap
    vmulpd  %ymm15, %ymm3, %ymm3            # alpha*Ap
    vmovupd (%r14,%rax,8), %ymm4            # r
    vsubpd  %ymm3, %ymm4, %ymm4             # r - alpha*Ap
    vmovupd %ymm4, (%r14,%rax,8)
    vmulpd  %ymm4, %ymm4, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Lup_v
.Lup_s:
    cmpq    %rbx, %rax
    jge     .Lup_h
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  (%r13,%rax,8), %xmm1, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    vmovsd  (%rdi,%rax,8), %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vmovsd  (%r14,%rax,8), %xmm4
    vsubsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    vmulsd  %xmm4, %xmm4, %xmm3
    vaddsd  %xmm3, %xmm7, %xmm7
    addq    $1, %rax
    jmp     .Lup_s
.Lup_h:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm7, %xmm0, %xmm0             # newrho
    vmovsd  32(%rsp), %xmm1                 # old rho
    vdivsd  %xmm1, %xmm0, %xmm2             # beta = newrho / rho
    vmovsd  %xmm0, 32(%rsp)                 # rho = newrho
    vmovsd  %xmm2, 64(%rsp)
    vbroadcastsd 64(%rsp), %ymm15           # beta

    # p = r + beta*p
    movq    %rbx, %rcx
    andq    $-4, %rcx
    xorl    %eax, %eax
.Lpu_v:
    cmpq    %rcx, %rax
    jge     .Lpu_s
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1            # beta*p
    vaddpd  (%r14,%rax,8), %ymm1, %ymm1     # r + beta*p
    vmovupd %ymm1, (%r15,%rax,8)
    addq    $4, %rax
    jmp     .Lpu_v
.Lpu_s:
    cmpq    %rbx, %rax
    jge     .Liter
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  (%r14,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r15,%rax,8)
    addq    $1, %rax
    jmp     .Lpu_s

.Ldone:
    vmovsd  32(%rsp), %xmm0                 # return final r.r
    vzeroupper
    addq    $96, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# -------------------------------------------------------------------
# .Lapply:  out =
