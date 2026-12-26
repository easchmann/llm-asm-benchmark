# gemver.s -- x86-64, GNU as, AT&T syntax, System V AMD64
#
# void gemver(long n, double alpha, double beta,
#             double *A, const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Args:  rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1,
#        r8=u2, r9=v2,  stack: w=[rsp+8], x=[rsp+16], y=[rsp+24], z=[rsp+32]
#
# Register map (after prologue):
#   rbx = n            r10 = 8*n (row byte count)
#   rsi = L4 = (8n)&-32         r12 = A
#   r13 = x            rbp = y
#   ymm14 = alpha broadcast    ymm15 = beta broadcast
# Phase A also uses: rdx=u1, rcx=v1, r8=u2, r9=v2,
#   r14 = &A[i][0], rdi = 8*i, r15 = row countdown, rax = column offset.

    .text
    .p2align 4
    .globl  gemver
    .type   gemver, @function
gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # stack args now at: w=56(%rsp), x=64(%rsp), y=72(%rsp), z=80(%rsp)

    movq    %rsi, %r12              # r12 = A
    movq    %rdi, %rbx              # rbx = n
    leaq    0(,%rdi,8), %r10        # r10 = 8*n
    movq    %r10, %rsi
    andq    $-32, %rsi              # rsi = L4 = (8n) & -32
    movq    64(%rsp), %r13          # r13 = x
    movq    72(%rsp), %rbp          # rbp = y
    vbroadcastsd %xmm0, %ymm14      # alpha, all lanes
    vbroadcastsd %xmm1, %ymm15      # beta,  all lanes

    # ---------------------------------------------------------------
    # Phase A (steps 1+2 fused):
    #   A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    #   x[j]    += beta*y[i] * A[i][j]      (uses the just-updated A row)
    # ---------------------------------------------------------------
    xorl    %edi, %edi              # rdi = 8*i
    movq    %r12, %r14              # r14 = &A[i][0]
    movq    %rbx, %r15              # row countdown
    testq   %r15, %r15
    jz      .LphaseB
.LrowA:
    vbroadcastsd (%rdx,%rdi), %ymm3     # ymm3 = u1[i]
    vbroadcastsd (%r8,%rdi), %ymm4      # ymm4 = u2[i]
    vmovsd  (%rbp,%rdi), %xmm5          # y[i]
    vmulsd  %xmm15, %xmm5, %xmm5        # beta*y[i]
    vbroadcastsd %xmm5, %ymm5           # ymm5 = t = beta*y[i]
    xorl    %eax, %eax
.LvecA:
    cmpq    %rsi, %rax
    jae     .LtailA
    vmovupd (%r14,%rax), %ymm0          # A[i][j..j+3]
    vmovupd (%rcx,%rax), %ymm1          # v1[j]
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r9,%rax), %ymm1           # v2[j]
    vmulpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0         # updated A chunk
    vmovupd %ymm0, (%r14,%rax)
    vmulpd  %ymm5, %ymm0, %ymm2         # t * A
    vmovupd (%r13,%rax), %ymm1          # x[j]
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax)
    addq    $32, %rax
    jmp     .LvecA
.LtailA:                                # at most 3 doubles
    cmpq    %r10, %rax
    jae     .LrowAnext
    vmovsd  (%r14,%rax), %xmm0
    vmulsd  (%rcx,%rax), %xmm3, %xmm1   # u1[i]*v1[j]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  (%r9,%rax), %xmm4, %xmm1    # u2[i]*v2[j]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rax)
    vmulsd  %xmm5, %xmm0, %xmm2         # t * A
    vmovsd  (%r13,%rax), %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax)
    addq    $8, %rax
    jmp     .LtailA
.LrowAnext:
    addq    %r10, %r14
    addq    $8, %rdi
    decq    %r15
    jnz     .LrowA

    # ---------------------------------------------------------------
    # Phase B (step 3): x[i] += z[i]
    # ---------------------------------------------------------------
.LphaseB:
    movq    80(%rsp), %r11              # r11 = z
    xorl    %eax, %eax
.LvecB:
    cmpq    %rsi, %rax
    jae     .LtailB
    vmovupd (%r13,%rax), %ymm0
    vaddpd  (%r11,%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rax)
    addq    $32, %rax
    jmp     .LvecB
.LtailB:
    cmpq    %r10, %rax
    jae     .LphaseC
    vmovsd  (%r13,%rax), %xmm0
    vaddsd  (%r11,%rax), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rax)
    addq    $8, %rax
    jmp     .LtailB

    # ---------------------------------------------------------------
    # Phase C (step 4): w[i] += alpha * sum_j A[i][j]*x[j]
    # ---------------------------------------------------------------
.LphaseC:
    movq    %r10, %r8
    andq    $-128, %r8                  # r8 = L16 = (8n) & -128
    movq    56(%rsp), %rdi              # rdi = &w[i], moves by 8
    movq    %r12, %r14                  # r14 = &A[i][0]
    movq    %rbx, %r15                  # row countdown
    testq   %r15, %r15
    jz      .Ldone
.LrowC:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %xmm8, %xmm8, %xmm8
    xorl    %eax, %eax
.Lc16:                                  # 16 doubles per iteration
    cmpq    %r8, %rax
    jae     .Lc4
    vmovupd (%r14,%rax), %ymm4
    vmulpd  (%r13,%rax), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd 32(%r14,%rax), %ymm5
    vmulpd  32(%r13,%rax), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd 64(%r14,%rax), %ymm6
    vmulpd  64(%r13,%rax), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    vmovupd 96(%r14,%rax), %ymm7
    vmulpd  96(%r13,%rax), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $128, %rax
    jmp     .Lc16
.Lc4:                                   # whole 4-double groups left
    cmpq    %rsi, %rax
    jae     .Lc1
    vmovupd (%r14,%rax), %ymm4
    vmulpd  (%r13,%rax), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rax
    jmp     .Lc4
.Lc1:                                   # at most 3 doubles
    cmpq    %r10, %rax
    jae     .LreduceC
    vmovsd  (%r14,%rax), %xmm4
    vmulsd  (%r13,%rax), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm8, %xmm8
    addq    $8, %rax
    jmp     .Lc1
.LreduceC:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0         # scalar row sum
    vaddsd  %xmm8, %xmm0, %xmm0         # + scalar tail part
    vmulsd  %xmm14, %xmm0, %xmm0        # * alpha
    vaddsd  (%rdi), %xmm0, %xmm0        # + w[i]
    vmovsd  %xmm0, (%rdi)
    addq    %r10, %r14
    addq    $8, %rdi
    decq    %r15
    jnz     .LrowC

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
