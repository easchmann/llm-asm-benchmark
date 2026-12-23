/* sort8.S — void sort8(long n, long *a)
 *
 * Sorts every consecutive group of 8 signed 64-bit integers (a[8g..8g+7])
 * in nondecreasing order.
 *
 * Strategy: 19-comparator Batcher sorting network for 8 elements,
 * applied to 4 groups at a time, data-parallel in ymm0..ymm7:
 * register ymmK lane j holds element K of group (base+ j), where the
 * base pointers are stride-64-byte apart. Each network comparator is
 * an elementwise compare-exchange (vpcmpgtq + 2 x vblendvpd), so each
 * of the 4 lanes independently runs the full sorting network.
 * Remaining groups ((n/8) mod 4) use the same network with cmov,
 * executed first; the SIMD loop then starts after them.
 *
 * Network (every comparator puts the smaller value on the lower index):
 *   sort halves: (0,1)(2,3)(0,2)(1,3)(1,2)   (4,5)(6,7)(4,6)(5,7)(5,6)
 *   odd-even merge of the two sorted halves:
 *   (0,4)(1,5)(2,6)(3,7) (2,4)(3,5) (1,2)(3,4)(5,6)
 *
 * Clobbers: rax, rcx, rdx, rsi, rdi, r8..r11, ymm0..ymm9 (all caller-saved).
 */
    .text
    .p2align 5
    .globl sort8
    .type  sort8, @function

/* Vector compare-exchange: swapping elementwise so that after this,
 * \a holds min(A,B) and \b holds max(A,B), signed qword lanes.
 * AT&T vblendvpd mask, s2, s1, dst  ==>  dst = (mask ? s2 : s1). */
.macro CG a, b
    vmovdqa   %ymm\a, %ymm9                     /* save original A */
    vpcmpgtq  %ymm\b, %ymm\a, %ymm8             /* mask = 1 where A > B */
    vblendvpd %ymm8, %ymm\b, %ymm9, %ymm\a      /* \a = (A>B) ? B : A  (min) */
    vblendvpd %ymm8, %ymm9, %ymm\b, %ymm\b      /* \b = (A>B) ? A : B  (max) */
.endm

/* Scalar compare-exchange: a[\a] <= a[\b], base pointer in %r10 */
.macro CGS a, b
    mov     8*\a(%r10), %rax
    mov     8*\b(%r10), %rdx
    cmp     %rdx, %rax                /* flags from rax - rdx */
    mov     %rdx, %rcx
    cmovg   %rax, %rcx                /* rcx = max(a[\a], a[\b]) */
    cmovg   %rdx, %rax                /* rax = min(a[\a], a[\b]) */
    mov     %rax, 8*\a(%r10)
    mov     %rcx, 8*\b(%r10)
.endm

sort8:
    /* tail groups first with the scalar network */
    mov     %rdi, %rax                /* n (multiple of 8) */
    mov     %rax, %rcx
    and     $24, %rcx                 /* (groups mod 4) * 8 bytes */
    shr     $3, %rcx                  /* number of tail groups: 0..3 */
    mov     %rcx, %r11
    mov     %rsi, %r10                /* scalar base pointer */
    test    %r11, %r11
    je      .Lsetup

    .p2align 5
.Ltail:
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
    add     $64, %r10
    dec     %r11
    jne     .Ltail

.Lsetup:
    /* blocks of 4 groups at a time with the SIMD network */
    mov     %rdi, %rcx
    shr     $5, %rcx                  /* n / 32 elements = complete 4-group blocks */

    /* r8..rsi = element-base pointers for the SIMD block:
       p_k  = base + 8k bytes, groups are 64 bytes apart, block is 256 bytes */
    mov     %r10, %r8
    lea     8(%r8), %r9
    lea     16(%r8), %r10
    lea     24(%r8), %r11
    lea     32(%r8), %rax
    lea     40(%r8), %rdx
    lea     48(%r8), %rdi
    lea     56(%r8), %rsi

    test    %rcx, %rcx
    je      .Ldone

    .p2align 5
.Lvec:
    /* ymmK <- element K of the 4 groups in this block (lane j = group j) */
    vmovdqu    (%r8),  %ymm0
    vmovdqu    (%r9),  %ymm1
    vmovdqu    (%r10), %ymm2
    vmovdqu    (%r11), %ymm3
    vmovdqu    (%rax), %ymm4
    vmovdqu    (%rdx), %ymm5
    vmovdqu    (%rdi), %ymm6
    vmovdqu    (%rsi), %ymm7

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

    vmovdqu    %ymm0, (%r8)
    vmovdqu    %ymm1, (%r9)
    vmovdqu    %ymm2, (%r10)
    vmovdqu    %ymm3, (%r11)
    vmovdqu    %ymm4, (%rax)
    vmovdqu    %ymm5, (%rdx)
    vmovdqu    %ymm6, (%rdi)
    vmovdqu    %ymm7, (%rsi)

    add     $256, %r8
    add     $256, %r9
    add     $256, %r10
    add     $256, %r11
    add     $256, %rax
    add     $256, %rdx
    add     $256, %rdi
    add     $256, %rsi
    dec     %rcx
    jne     .Lvec

.Ldone:
    vzeroupper
    ret
.size sort8, .-sort8
