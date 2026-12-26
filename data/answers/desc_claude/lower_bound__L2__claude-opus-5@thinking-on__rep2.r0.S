    .text
    .globl  lower_bound
    .type   lower_bound, @function

/* rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */
lower_bound:
    pushq   %rbx

    testq   %rdx, %rdx
    jle     .Ldone

    movq    %rdx, %rbx
    shrq    $3, %rbx                /* number of 8-key blocks */
    jz      .Ltail

/* ---------------- vector path: 8 keys per block ---------------- */
.Lblock8:
    vmovdqu (%rcx), %ymm0           /* keys[0..3]   */
    vmovdqu 32(%rcx), %ymm1         /* keys[4..7]   */
    vpxor   %xmm2, %xmm2, %xmm2     /* base lo = 0  */
    vpxor   %xmm3, %xmm3, %xmm3     /* base hi = 0  */

    movq    %rdi, %rax              /* len = n      */
    cmpq    $1, %rax
    jbe     .Lv8done

.Lv8loop:
    movq    %rax, %r9
    shrq    $1, %r9                 /* half = len>>1 */
    subq    %r9, %rax               /* len -= half   */

    vmovq   %r9, %xmm4
    vpbroadcastq %xmm4, %ymm4       /* half broadcast */

    vpaddq  %ymm4, %ymm2, %ymm5     /* probe = base + half */
    vpaddq  %ymm4, %ymm3, %ymm6

    vpcmpeqd %ymm7, %ymm7, %ymm7    /* gather masks = all ones */
    vpcmpeqd %ymm8, %ymm8, %ymm8
    vpgatherqq %ymm7, (%rsi,%ymm5,8), %ymm9
    vpgatherqq %ymm8, (%rsi,%ymm6,8), %ymm10

    vpcmpgtq %ymm9,  %ymm0, %ymm11  /* key > a[probe]  <=> a[probe] < key */
    vpcmpgtq %ymm10, %ymm1, %ymm12
    vpand   %ymm4, %ymm11, %ymm11   /* half where taken, else 0 */
    vpand   %ymm4, %ymm12, %ymm12
    vpaddq  %ymm11, %ymm2, %ymm2
    vpaddq  %ymm12, %ymm3, %ymm3

    cmpq    $1, %rax
    ja      .Lv8loop

.Lv8done:
    /* result = base + (sorted[base] < key) */
    vpcmpeqd %ymm7, %ymm7, %ymm7
    vpcmpeqd %ymm8, %ymm8, %ymm8
    vpgatherqq %ymm7, (%rsi,%ymm2,8), %ymm9
    vpgatherqq %ymm8, (%rsi,%ymm3,8), %ymm10

    vpcmpgtq %ymm9,  %ymm0, %ymm11
    vpcmpgtq %ymm10, %ymm1, %ymm12
    vpsubq  %ymm11, %ymm2, %ymm2    /* subtract -1 == add 1 */
    vpsubq  %ymm12, %ymm3, %ymm3

    vmovdqu %ymm2, (%r8)
    vmovdqu %ymm3, 32(%r8)

    addq    $64, %rcx
    addq    $64, %r8
    decq    %rbx
    jnz     .Lblock8

/* ---------------- scalar tail: q mod 8 keys ---------------- */
.Ltail:
    andq    $7, %rdx
    jz      .Ldone

.Lscalar:
    movq    (%rcx), %rax            /* key  */
    xorl    %r9d, %r9d              /* base */
    movq    %rdi, %r10              /* len  */
    cmpq    $1, %r10
    jbe     .Lsdone

.Lsloop:
    movq    %r10, %r11
    shrq    $1, %r11                /* half */
    subq    %r11, %r10              /* len -= half */
    leaq    (%r9,%r11), %rbx        /* probe = base + half */
    cmpq    %rax, (%rsi,%rbx,8)     /* sorted[probe] - key */
    cmovl   %rbx, %r9               /* if sorted[probe] < key: base = probe */
    cmpq    $1, %r10
    ja      .Lsloop

.Lsdone:
    xorl    %r11d, %r11d
    cmpq    %rax, (%rsi,%r9,8)
    setl    %r11b
    addq    %r11, %r9
    movq    %r9, (%r8)

    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Lscalar

.Ldone:
    vzeroupper
    popq    %rbx
    ret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
