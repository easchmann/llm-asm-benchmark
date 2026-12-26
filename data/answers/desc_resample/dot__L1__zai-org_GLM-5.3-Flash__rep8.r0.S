    .text
    .p2align 4
.globl dot
.type dot, @function
dot:
    /* rdi = n, rsi = x, rdx = y; result in xmm0 */
    vxorpd  %ymm0, %ymm0, %ymm0      /* acc0 */
    vxorpd  %ymm1, %ymm1, %ymm1      /* acc1 */
    mov     %rdi, %rcx               /* rcx = remaining count */

    /* ---- main loop: 8 doubles per iteration ---- */
    .p2align 4
.Lloop8:
    cmp     $8, %rcx
    jb      .Lloop4
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd 32(%rsi), %ymm2
    vmovupd 32(%rdx), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    add     $64, %rsi
    add     $64, %rdx
    sub     $8, %rcx
    jmp     .Lloop8

    /* ---- 4 doubles (one full ymm) ---- */
    .p2align 4
.Lloop4:
    cmp     $4, %rcx
    jb      .Ltail
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rcx
    jmp     .Lloop4

    /* ---- scalar tail: 1..3 doubles ---- */
    .p2align 4
.Ltail:
    test    %rcx, %rcx
    jz      .Lreduce
.Ltail_loop:
    vmovsd  (%rsi), %xmm2
    vmulsd  (%rdx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Ltail_loop

    /* ---- horizontal reduction ---- */
    .p2align 4
.Lreduce:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1      /* acc1 pairs summed */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0      /* acc0 pairs summed */
    vaddpd  %xmm0, %xmm1, %xmm0      /* combine accumulators */
    vhaddpd %xmm0, %xmm0, %xmm0      /* full horizontal sum into low lane */
    vzeroupper
    ret
.size dot, .-dot
