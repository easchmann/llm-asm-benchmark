.section .text
.globl dot
.type dot, @function
dot:
    /* Save arguments */
    movq    %rdi, %r10          # r10 = n
    movq    %rsi, %r8           # r8 = x pointer
    movq    %rdx, %r9           # r9 = y pointer

    /* Zero four 256-bit accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* 16-element vector loop (4 x 256-bit loads per iteration) */
    movq    %r10, %rcx
    shrq    $4, %rcx            # rcx = n / 16
    testq   %rcx, %rcx
    jz      after_16_loop

loop_16:
    /* Load 4 vectors from x and y (offsets 0, 32, 64, 96) */
    vmovupd (%r8), %ymm4
    vmovupd (%r9), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm0, %ymm4, %ymm0

    vmovupd 32(%r8), %ymm4
    vmovupd 32(%r9), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm1, %ymm4, %ymm1

    vmovupd 64(%r8), %ymm4
    vmovupd 64(%r9), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm2, %ymm4, %ymm2

    vmovupd 96(%r8), %ymm4
    vmovupd 96(%r9), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm3

    addq    $128, %r8
    addq    $128, %r9
    decq    %rcx
    jnz     loop_16

after_16_loop:
    /* Horizontal reduction of ymm0..ymm3 into xmm0 */
    /* ymm0 */
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm0, %xmm4, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    /* ymm1 */
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm1, %xmm4, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    /* ymm2 */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm2, %xmm4, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    /* ymm3 */
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm3, %xmm4, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    /* 4-element vector loop (processes remainder up to 15 elements in chunks of 4) */
    movq    %r10, %rcx
    andq    $15, %rcx           # rcx = n % 16
    movq    %rcx, %rax
    shrq    $2, %rax            # rax = (n % 16) / 4
    testq   %rax, %rax
    jz      scalar_tail

    vxorpd  %ymm4, %ymm4, %ymm4 # accumulator for 4-element loop
loop_4:
    vmovupd (%r8), %ymm5
    vmovupd (%r9), %ymm6
    vmulpd  %ymm5, %ymm6, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm4
    addq    $32, %r8
    addq    $32, %r9
    decq    %rax
    jnz     loop_4

    /* Horizontal reduction of ymm4 into xmm0 */
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm4, %xmm5, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

scalar_tail:
    /* Scalar tail (1-3 elements) */
    andq    $3, %rcx            # rcx = n % 4
    testq   %rcx, %rcx
    jz      done
scalar_loop:
    movsd   (%r8), %xmm1
    mulsd   (%r9), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     scalar_loop

done:
    ret
.size dot, .-dot
