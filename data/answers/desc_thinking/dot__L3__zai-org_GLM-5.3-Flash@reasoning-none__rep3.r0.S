/* call-id: 394219 */
        .text
        .p2align 4
        .globl  dot
        .type   dot, @function
dot:
        /* n = %rdi, x = %rsi, y = %rdx; result returned in %xmm0 */

        /* %rcx = number of full 4-double blocks (n/4), %rdi = tail count (n%4) */
        movq    %rdi, %rcx
        shrq    $2, %rcx
        andl    $3, %edi

        vxorpd  %ymm0, %ymm0, %ymm0     /* vector accumulator A */
        vxorpd  %ymm1, %ymm1, %ymm1     /* vector accumulator B */

        /* main loop: process 8 doubles per iteration (two 4-blocks, 2 accumulators) */
.Lmain8:
        cmpq    $2, %rcx
        jb      .Lmain4
        vmovupd (%rsi), %ymm2
        vmulpd  (%rdx), %ymm2, %ymm2
        vmovupd 32(%rsi), %ymm3
        vmulpd  32(%rdx), %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %rsi
        addq    $64, %rdx
        subq    $2, %rcx
        jne     .Lmain8

        /* one remaining 4-double block, if any */
.Lmain4:
        testq   %rcx, %rcx
        jz      .Lreduce
.Lblock4:
        vmovupd (%rsi), %ymm2
        vmulpd  (%rdx), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jne     .Lblock4

        /* horizontal reduction: ymm0 -> xmm0 (sum of 4 lanes) */
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        /* scalar tail: 0..3 remaining elements */
.Ltail:
        testq   %rdi, %rdi
        jz      .Ldone
.Ltail_loop:
        movsd   (%rsi), %xmm1
        mulsd   (%rdx), %xmm1
        addsd   %xmm1, %xmm0
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jne     .Ltail_loop
.Ldone:
        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
