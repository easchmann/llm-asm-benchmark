    .text
    .p2align 4
    .globl trmv
    .type trmv, @function
trmv:
    testq   %rdi, %rdi
    je      .Lreturn

    movq    %rdi, %r8
    shlq    $3, %r8                 /* row stride = n * sizeof(double) */
    movq    %rsi, %r10              /* r10 = &L[i*n] */
    xorl    %r9d, %r9d              /* i = 0 */

.Lrow_loop:
    movq    %r9, %rax
    incq    %rax                    /* remaining row length = i + 1 */
    xorl    %r11d, %r11d            /* j = 0 */

    cmpq    $8, %rax
    jb      .Lsmall_row

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

.Lrow8_loop:
    vmovupd (%r10,%r11,8), %ymm2
    vmovupd (%rdx,%r11,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovupd 32(%r10,%r11,8), %ymm4
    vmovupd 32(%rdx,%r11,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    addq    $8, %r11
    subq    $8, %rax
    cmpq    $8, %rax
    jae     .Lrow8_loop

    cmpq    $4, %rax
    jb      .Lreduce
    vmovupd (%r10,%r11,8), %ymm2
    vmovupd (%rdx,%r11,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %r11
    subq    $4, %rax

.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    testq   %rax, %rax
    je      .Lstore
.Ltail_loop:
    vmovsd  (%r10,%r11,8), %xmm4
    vmulsd  (%rdx,%r11,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    incq    %r11
    subq    $1, %rax
    jne     .Ltail_loop
    jmp     .Lstore

.Lsmall_row:
    vxorpd  %xmm0, %xmm0, %xmm0
.Lsmall_loop:
    vmovsd  (%r10,%r11,8), %xmm4
    vmulsd  (%rdx,%r11,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    incq    %r11
    subq    $1, %rax
    jne     .Lsmall_loop

.Lstore:
    vmovsd  %xmm0, (%rcx,%r9,8)
    addq    %r8, %r10
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lrow_loop

.Lreturn:
    vzeroupper
    ret
    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
