    .section .text
    .globl  trmv
    .type   trmv, @function
    .p2align 4, 0x90

trmv:
    /* rdi = n, rsi = L, rdx = x, rcx = y */

    movq    %rdi, %rax
    salq    $3, %rax            /* row stride in bytes */

    xorq    %r11, %r11          /* i */
    movq    %rsi, %r9           /* pointer to row i */

    .p2align 4, 0x90
.Lrow_loop:
    leaq    1(%r11), %r8        /* element count for row: i + 1 */
    xorq    %r10, %r10          /* byte offset within row/x */

    /* Keep 16 vector elements in four independent accumulators. */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

.Lvector16_loop:
    cmpq    $16, %r8
    jb      .Lcombine

    vmovupd (%r9,%r10,1), %ymm4
    vmulpd (%rdx,%r10,1), %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    vmovupd 32(%r9,%r10,1), %ymm4
    vmulpd 32(%rdx,%r10,1), %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1

    vmovupd 64(%r9,%r10,1), %ymm4
    vmulpd 64(%rdx,%r10,1), %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2

    vmovupd 96(%r9,%r10,1), %ymm4
    vmulpd 96(%rdx,%r10,1), %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3

    addq    $128, %r10
    subq    $16, %r8
    jmp     .Lvector16_loop

.Lcombine:
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

.Lvector4_loop:
    cmpq    $4, %r8
    jb      .Lhorizontal_sum

    vmovupd (%r9,%r10,1), %ymm4
    vmulpd (%rdx,%r10,1), %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    addq    $32, %r10
    subq    $4, %r8
    jmp     .Lvector4_loop

.Lhorizontal_sum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vshufpd $1, %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* Remaining one to three elements. */
.Ltail_loop:
    testq   %r8, %r8
    je      .Lstore_result

    vmovsd  (%r9,%r10,1), %xmm1
    vmulsd  (%rdx,%r10,1), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %r10
    decq    %r8
    jmp     .Ltail_loop

.Lstore_result:
    vmovsd  %xmm0, (%rcx,%r11,8)

    incq    %r11
    addq    %rax, %r9
    cmpq    %rdi, %r11
    jb      .Lrow_loop

    vzeroupper
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
