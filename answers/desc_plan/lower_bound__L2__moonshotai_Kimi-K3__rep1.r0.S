    .text
    .globl  lower_bound
    .type   lower_bound, @function

/* void lower_bound(long n, const long *sorted, long q,
                    const long *keys, long *idx)
 * RDI = n, RSI = sorted, RDX = q, RCX = keys, R8 = idx
 *
 * Registers:
 *   R9  = vector block offset / scalar L
 *   R10 = p in vector part / candidate c in scalar tail
 *   R11 = q & -4 / scalar tail offset
 *   RAX = current step s
 *   RBX = scalar key (callee-saved)
 *   YMM0 = keys        YMM1 = L          YMM2 = broadcast n
 *   YMM3 = c           YMM4 = c<n mask   YMM5 = gather mask copy
 *   YMM6 = gathered    YMM7 = val<key    YMM8 = combined mask
 *   YMM9 = broadcast s YMM10 = all ones
 */
lower_bound:
    pushq   %rbx

    /* R11 = largest multiple of 4 <= q */
    movq    %rdx, %r11
    andq    $-4, %r11

    /* R10 = p = greatest power of two <= n  (n >= 1, so BSR is valid) */
    xorl    %r10d, %r10d
    bsrq    %rdi, %rax
    btsq    %rax, %r10

    /* vector constants */
    vmovq   %rdi, %xmm2
    vpbroadcastq %xmm2, %ymm2           /* n in every lane */
    vpcmpeqd %ymm10, %ymm10, %ymm10     /* -1 in every lane */

    xorl    %r9d, %r9d                  /* element offset */
    testq   %r11, %r11
    je      .Ltail

.Lvec_block:
    vmovdqu (%rcx,%r9,8), %ymm0         /* four keys */
    vmovdqa %ymm10, %ymm1               /* L = -1 */
    movq    %r10, %rax                  /* s = p */

.Lvec_probe:
    testq   %rax, %rax
    je      .Lvec_store
    vmovq   %rax, %xmm9
    vpbroadcastq %xmm9, %ymm9           /* s in every lane */
    vpaddq  %ymm9, %ymm1, %ymm3         /* c = L + s */
    vpcmpgtq %ymm3, %ymm2, %ymm4        /* c < n  (signed, n > c) */
    vmovdqa %ymm4, %ymm5                /* gather clears its mask */
    vpgatherqq %ymm5, (%rsi,%ymm3,8), %ymm6
    vpcmpgtq %ymm6, %ymm0, %ymm7        /* sorted[c] < key (signed) */
    vpand   %ymm4, %ymm7, %ymm8         /* in range && strictly less */
    vpblendvb %ymm8, %ymm3, %ymm1, %ymm1 /* L = mask ? c : L */
    shrq    $1, %rax
    jmp     .Lvec_probe

.Lvec_store:
    vpsubq  %ymm10, %ymm1, %ymm1        /* L + 1 */
    vmovdqu %ymm1, (%r8,%r9,8)
    addq    $4, %r9
    cmpq    %r9, %r11
    jne     .Lvec_block

.Ltail:
    /* scalar remainder: while R11 < RDX */
.Ltail_loop:
    cmpq    %r11, %rdx
    jbe     .Ldone
    movq    (%rcx,%r11,8), %rbx         /* key */
    movq    $-1, %r9                    /* L = -1 */
    xorl    %eax, %eax
    bsrq    %rdi, %r10
    btsq    %r10, %rax                  /* s = greatest power of two <= n */

.Ltail_probe:
    testq   %rax, %rax
    je      .Ltail_store
    leaq    (%r9,%rax), %r10            /* c = L + s */
    cmpq    %rdi, %r10
    jge     .Ltail_skip                 /* c >= n: never touch sorted */
    cmpq    %rbx, (%rsi,%r10,8)
    jge     .Ltail_skip                 /* sorted[c] >= key */
    movq    %r10, %r9                   /* L = c */
.Ltail_skip:
    shrq    $1, %rax
    jmp     .Ltail_probe

.Ltail_store:
    incq    %r9                         /* L + 1 */
    movq    %r9, (%r8,%r11,8)
    incq    %r11
    jmp     .Ltail_loop

.Ldone:
    vzeroupper
    popq    %rbx
    ret
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
