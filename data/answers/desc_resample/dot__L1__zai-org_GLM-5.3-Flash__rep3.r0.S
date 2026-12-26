# double dot(long n, const double *x, const double *y)
# System V AMD64: n -> rdi, x -> rsi, y -> rdx, result -> xmm0
# GNU assembler, AT&T syntax

        .text
        .globl  dot
        .type   dot, @function
dot:
        # s (xmm0) <- 0
        vxorpd  %xmm0, %xmm0, %xmm0
        testq   %rdi, %rdi
        jz      .Ldone

        # r8 = n - (n % 4)  : number of elements handled by vector loop
        movq    %rdi, %r8
        andq    $-4, %r8
        # r9 = n % 4        : remainder count
        movq    %rdi, %r9
        subq    %r8, %r9
        # rax = iterations of 4-element blocks
        movq    %r8, %rax
        shrq    $2, %rax
        testq   %rax, %rax
        jz      .Lrem_setup

        # accumulators
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2

        .p2align 4
.Lloop:
        vmovupd (%rsi), %xmm3
        vmovupd (%rdx), %xmm4
        vmulpd  %xmm4, %xmm3, %xmm3
        vaddpd  %xmm3, %xmm1, %xmm1

        vmovupd 16(%rsi), %xmm3
        vmovupd 16(%rdx), %xmm4
        vmulpd  %xmm4, %xmm3, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rax
        jnz     .Lloop

        # fold accumulators into s
        vaddpd  %xmm2, %xmm1, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0

.Lrem_setup:
        testq   %r9, %r9
        jz      .Ldone

        .p2align 4
.Lsloop:
        vmovsd  (%rsi), %xmm3
        vmulsd  (%rdx), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r9
        jnz     .Lsloop

.Ldone:
        ret
.Lend:
        .size   dot, .Lend - dot
