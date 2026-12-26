/* dot.S - double dot(n, x, y) for x86-64 Linux, System V ABI (GNU as, AT&T) */
    .text
    .globl  dot
    .p2align 4

/* rdi = n, rsi = x, rdx = y; result in xmm0 */
dot:
    /* %xmm2 is the master accumulator, never clobbered below */
    vxorpd      %xmm2, %xmm2, %xmm2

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

    /* horizontal reduction of the vector accumulators into %xmm4[63:0] */
    vaddpd      %ymm5, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm0
    vaddpd      %xmm0, %xmm4, %xmm4     /* low half holds the two pair sums */
    vhaddpd     %xmm4, %xmm4, %xmm4     /* xmm4[63:0] = total vector sum    */
    vaddsd      %xmm4, %xmm2, %xmm2     /* fold into master accumulator     */

.Ltail:
    /* handle remaining n % 8 elements one at a time */
    testq       %rax, %rax
    jz          .Ldone

    .p2align 4
.Ltail_loop:
    vmovsd      (%rsi), %xmm0
    vmulsd      (%rdx), %xmm0, %xmm0
    vaddsd      %xmm0, %xmm2, %xmm2
    addq        $8, %rsi
    addq        $8, %rdx
    decq        %rax
    jnz         .Ltail_loop

.Ldone:
    vmovapd     %xmm2, %xmm0
    vzeroupper
    ret

    .size   dot, . - dot
