/* dot product implementation using AVX2 */
    .text
    .globl dot
dot:
    /* rdi = n, rsi = x, rdx = y */
    xorl    %eax, %eax              /* loop index i = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator 0 */
    vxorpd  %ymm1, %ymm1, %ymm1     /* accumulator 1 */
    mov     %rdi, %rcx              /* remaining count = n */

.Lloop8:
    cmp     $8, %rcx
    jl      .Ltail                  /* if fewer than 8 elements left */

    /* process 4 elements */
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    /* process next 4 elements */
    vmovupd 32(%rsi,%rax,8), %ymm2
    vmovupd 32(%rdx,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    add     $8, %rax                /* i += 8 */
    sub     $8, %rcx
    jmp     .Lloop8

.Ltail:
    /* combine the two vector accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0

    /* handle 4 remaining elements (if any) */
    cmp     $4, %rcx
    jl      .Lscalar_tail

    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $4, %rax
    sub     $4, %rcx

.Lscalar_tail:
    test    %rcx, %rcx
    jz      .Ldone

.Lscalar:
    movsd   (%rsi,%rax,8), %xmm2
    movsd   (%rdx,%rax,8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    inc     %rax
    dec     %rcx
    jnz     .Lscalar

.Ldone:
    vzeroupper
    ret
