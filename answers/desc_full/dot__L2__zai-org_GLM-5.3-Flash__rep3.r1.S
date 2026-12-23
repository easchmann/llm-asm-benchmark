    .text
    .p2align 4
    .globl  dot
    .type   dot, @function

# double dot(long n, const double *x, const double *y)
# rdi = n, rsi = x, rdx = y, result in xmm0
dot:
    # zero accumulators
    vxorpd      %xmm0, %xmm0, %xmm0     # scalar accumulator (lane 0)
    vxorpd      %ymm1, %ymm1, %ymm1     # vector accumulator A
    vxorpd      %ymm2, %ymm2, %ymm2     # vector accumulator B

    # number of 8-double blocks
    movq        %rdi, %r8
    shrq        $3, %r8
    testq       %r8, %r8
    jz          .Lremain8

.Lloop8:
    vmovupd     (%rsi), %ymm3
    vmulpd      (%rdx), %ymm3, %ymm3
    vaddpd      %ymm3, %ymm1, %ymm1

    vmovupd     32(%rsi), %ymm3
    vmulpd      32(%rdx), %ymm3, %ymm3
    vaddpd      %ymm3, %ymm2, %ymm2

    addq        $64, %rsi
    addq        $64, %rdx
    decq        %r8
    jnz         .Lloop8

.Lremain8:
    # horizontal reduction of accumulator A
    vextractf128 $1, %ymm1, %xmm3
    vaddpd      %xmm3, %xmm1, %xmm1     # xmm1 = [a0+a2, a1+a3]
    vhaddpd     %xmm1, %xmm1, %xmm1     # both lanes = total sum
    vaddsd      %xmm1, %xmm0, %xmm0

    # next block of 4 doubles (if any)
    movq        %rdi, %rax
    andq        $4, %rax
    jz          .Lno4
    vmovupd     (%rsi), %xmm3
    vmulpd      (%rdx), %xmm3, %xmm3
    vhaddpd     %xmm3, %xmm3, %xmm3     # both lanes = p0+p1+p2+p3
    vaddsd      %xmm3, %xmm0, %xmm0
    addq        $32, %rsi
    addq        $32, %rdx
.Lno4:
    # remaining 0..3 elements, scalar loop
    movq        %rdi, %rax
    andq        $3, %rax
.Lscalar:
    testq       %rax, %rax
    jz          .Ldone
    vmovsd      (%rsi), %xmm3
    vmulsd      (%rdx), %xmm3, %xmm3
    vaddsd      %xmm3, %xmm0, %xmm0
    addq        $8, %rsi
    addq        $8, %rdx
    decq        %rax
    jnz         .Lscalar

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
