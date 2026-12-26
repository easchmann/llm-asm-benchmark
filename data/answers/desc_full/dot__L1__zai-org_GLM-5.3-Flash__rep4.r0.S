/* dot.S - double dot(n, x, y) for x86-64 Linux, System V ABI (GNU as, AT&T) */
    .text
    .globl  dot
    .p2align 4

/* rdi = n, rsi = x, rdx = y; result in xmm0 */
dot:
    /* scalar accumulator for the tail */
    vxorpd      %xmm0, %xmm0, %xmm0

    /* split n: rax = n % 8 (tail elements), rdi = n / 8 (vector blocks) */
    movq        %rdi, %rax
    andq        $7, %rax
    shrq        $3, %rdi

    /* main vector loop if there is at least one block of 8 doubles */
    testq       %rdi, %rdi
    jz          .Ltail

    /* zero the two vector accumulators */
    vxorpd      %ymm4, %ymm4, %ymm4
    vxorpd      %ymm5, %ymm5, %ymm5

    .p2align 4
.Lvec:
    vmovupd     (%rsi), %ymm0
    vmovupd     32(%rsi), %ymm1
    vmulpd      (%rdx), %ymm0, %ymm0
    vmulpd      32(%rdx), %ymm1, %ymm1
    vaddpd      %ymm0, %ymm4, %ymm4
    vaddpd      %ymm1, %ymm5, %ymm5
    addq        $64, %rsi
    addq        $64, %rdx
    decq        %rdi
    jnz         .Lvec

    /* horizontal reduction of the vector accumulators into xmm0 */
    vaddpd      %ymm5, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm1
    vaddpd      %xmm1, %xmm4, %xmm4     /* low half now holds [s0, s1] */
    vhaddpd     %xmm4, %xmm4, %xmm4     /* xmm4[63:0] = s0 + s1        */
    vaddsd      %xmm4, %xmm0, %xmm0

.Ltail:
    /* handle remaining n % 8 elements one at a time */
    testq       %rax, %rax
    jz          .Ldone

    .p2align 4
.Ltail_loop:
    movsd       (%rsi), %xmm1
    mulsd       (%rdx), %xmm1
    addsd       %xmm1, %xmm0
    addq        $8, %rsi
    addq        $8, %rdx
    decq        %rax
    jnz         .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size   dot, . - dot
