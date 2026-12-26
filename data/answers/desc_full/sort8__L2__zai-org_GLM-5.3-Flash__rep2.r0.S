/* sort8.S — void sort8(long n, long *a)
 *
 * Sorts every consecutive group of 8 signed 64-bit integers (a[8g..8g+7])
 * in nondecreasing order.
 *
 * Strategy: 19-comparator sorting network for 8 elements, applied to
 * 4 groups at a time, data-parallel in ymm registers: lane k of ymmK
 * holds element k of each of the 4 groups, so each network comparator
 * is an elementwise compare-exchange (vpcmpgtq + 2 x vblendvpd).
 * Remaining groups ((n/8) mod 4) use the same network with cmov.
 *
 * Network (all comparators put the smaller value on the lower index):
 *   sort halves: (0,1)(2,3)(0,2)(1,3)(1,2)   (4,5)(6,7)(4,6)(5,7)(5,6)
 *   odd-even merge of the two sorted halves:
 *   (0,4)(1,5)(2,6)(3,7) (2,4)(3,5) (1,2)(3,4)(5,6)
 *
 * Clobbers: rax, rcx, rdx, rsi, r10, r11, ymm0-9.
 */
    .text
    .p2align 5
    .globl sort8
    .type  sort8, @function

/* Vector compare-exchange: %ymm\a <= %ymm\b elementwise (signed qwords).
 * AT&T blendv operands: mask, else-src, then-src, dst. */
.macro CG a, b
    vmovdqa   %ymm\a, %ymm9                  /* keep original A */
    vpcmpgtq  %ymm\b, %ymm\a, %ymm8          /* mask = (A > B) */
    vblendvpd %ymm8, %ymm\a, %ymm\b, %ymm\a  /* A = (A>B) ? B : A   (min) */
    vblendvpd %ymm8, %ymm\b, %ymm9, %ymm\b   /* B = (A>B) ? A : B   (max) */
.endm

/* Scalar compare-exchange: a[\a] <= a[\b] */
.macro CGS a, b
    mov     8*\a(%rsi), %rax
    mov     8*\b(%rsi), %rdx
    cmp     %rdx, %rax                /* rax - rdx */
    mov     %rdx, %rcx
    cmovg   %rax, %rcx                /* rcx = max(a, b) */
    cmovg   %rdx, %rax                /* rax = min(a, b) */
    mov     %rax, 8*\a(%rsi)
    mov     %rcx, 8*\b(%rsi)
.endm

sort8:
    mov     %rdi, %rax                /* rdi = n */
    shr     $3, %rax                  /* number of 8-element groups */
    mov     %rax, %r11
    and     $3, %r11                  /* leftover groups (0..3) */
    shr     $2, %rax                  /* full blocks of 4 groups */
    mov     %rax, %rcx
    test    %rcx, %rcx
    je      .Ltail

    .p2align 5
.Lvec:
    /* ymmK <- element K of 4 consecutive groups (stride 64 bytes) */
    vmovdqu    (%rsi),   %ymm0
    vmovdqu    8(%rsi),  %ymm1
    vmovdqu    16(%rsi), %ymm2
    vmovdqu    24(%rsi), %ymm3
    vmovdqu    32(%rsi), %ymm4
    vmovdqu    40(%rsi), %ymm5
    vmovdqu    48(%rsi), %ymm6
    vmovdqu    56(%rsi), %ymm7

    CG 0 1
    CG 2 3
    CG 4 5
    CG 6 7
    CG 0 2
    CG 1 3
    CG 4 6
    CG 5 7
    CG 1 2
    CG 5 6
    CG 0 4
    CG 1 5
    CG 2 6
    CG 3 7
    CG 2 4
    CG 3 5
    CG 1 2
    CG 3 4
    CG 5 6

    vmovdqu    %ymm0, (%rsi)
    vmovdqu    %ymm1, 8(%rsi)
    vmovdqu    %ymm2, 16(%rsi)
    vmovdqu    %ymm3, 24(%rsi)
    vmovdqu    %ymm4, 32(%rsi)
    vmovdqu    %ymm5, 40(%rsi)
    vmovdqu    %ymm6, 48(%rsi)
    vmovdqu    %ymm7, 56(%rsi)

    add     $256, %rsi                /* next 4 groups */
    dec     %rcx
    jne     .Lvec

.Ltail:
    test    %r11, %r11
    je      .Ldone
    mov     %r11, %r10

.Lscal:
    /* Same 19-comparator network, one group (64 bytes) at a time */
    CGS 0 1
    CGS 2 3
    CGS 4 5
    CGS 6 7
    CGS 0 2
    CGS 1 3
    CGS 4 6
    CGS 5 7
    CGS 1 2
    CGS 5 6
    CGS 0 4
    CGS 1 5
    CGS 2 6
    CGS 3 7
    CGS 2 4
    CGS 3 5
    CGS 1 2
    CGS 3 4
    CGS 5 6

    add     $64, %rsi
    dec     %r10
    jne     .Lscal

.Ldone:
    vzeroupper
    ret
.size sort8, .-sort8
