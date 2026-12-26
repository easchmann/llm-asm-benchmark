/* lower_bound: for each t in [0,q): idx[t] = min{ i in [0,n] : i==n or sorted[i] >= keys[t] }
 *
 * Strategy:
 *  - Process queries in batches of 4 using AVX2: each lane runs its own
 *    binary search over sorted[]; the 4 "mid" indices are fetched with
 *    vpgatherqq (indices are always < n, so gathers are in-bounds).
 *  - Remaining q % 4 queries (at most 3) are handled with a scalar
 *    binary search and only write idx[0..q-1].
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI.
 */

    .section .text
    .p2align 4
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    /* rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */

    movq    %rcx, %r9               /* r9 = keys pointer */
    movq    %r8,  %r11              /* r11 = idx pointer */
    movq    %rdx, %r10
    shrq    $2,   %r10              /* r10 = number of full 4-lane batches */
    testq   %r10, %r10
    je      .Ltail

/* ---------------- vectorized binary search, 4 queries at a time --------- */
.Lbatch:
    vpcmpeqq %ymm6, %ymm6, %ymm6    /* ymm6 = all-ones (gather mask / "+1") */
    vpxorq   %ymm0, %ymm0, %ymm0    /* ymm0 = lo = 0 per lane */
    vpbroadcastq %rdi, %ymm1        /* ymm1 = hi = n per lane */
    vmovdqu  (%r9), %ymm2           /* ymm2 = 4 keys */

.Lbs:
    vpaddq   %ymm0, %ymm1, %ymm5    /* mid = lo + hi            */
    vpsrlq   $1, %ymm5, %ymm5       /* mid = (lo+hi) >> 1       */
    vpgatherqq %ymm4, (%rsi,%xmm5,8), %ymm6   /* ymm4 = sorted[mid] */
    vpcmpgtq %ymm4, %ymm2, %ymm7    /* ymm7 = (sorted[mid] < key) lanes */
    vpaddq   %ymm6, %ymm5, %ymm8    /* mid + 1                  */
    vpblendvb %ymm7, %ymm8, %ymm0, %ymm0    /* lo = val<key ? mid+1 : lo */
    vpxorq   %ymm6, %ymm7, %ymm9    /* ymm9 = ~(sorted[mid] < key)      */
    vpblendvb %ymm9, %ymm5, %ymm1, %ymm1    /* hi = !(val<key) ? mid : hi */

    vpcmpgtq %ymm0, %ymm1, %ymm10   /* ymm10 = (hi > lo) lanes  */
    vmovmskps %ymm10, %eax
    testl    %eax, %eax
    jne      .Lbs

    vmovdqu  %ymm0, (%r11)          /* idx[4t..4t+3] = lo (= answer) */
    addq     $32, %r9
    addq     $32, %r11
    decq     %r10
    jne      .Lbatch

/* ---------------- scalar binary search for remaining queries ------------ */
.Ltail:
    movq    %rdx, %rax
    andl    $3,   %eax              /* number of leftover queries */
    je      .Ldone

.Ltq:
    movq    (%r9), %rcx             /* key                       */
    xorl    %r10d, %r10d            /* lo = 0                    */
    movq    %rdi,  %r8              /* hi = n                    */
.Ltb:
    cmpq    %r8, %r10               /* lo >= hi ?                */
    jae     .Lts
    leaq    (%r10,%r8), %rdx
    shrq    $1,   %rdx              /* mid = (lo+hi) >> 1        */
    cmpq    %rcx, (%rsi,%rdx,8)     /* sorted[mid] vs key        */
    jge     .Lth                    /* sorted[mid] >= key -> hi = mid */
    leaq    1(%rdx), %r10           /* else lo = mid + 1         */
    jmp     .Ltb
.Lth:
    movq    %rdx, %r8
    jmp     .Ltb
.Lts:
    movq    %r10, (%r11)            /* idx[t] = lo               */
    addq    $8,   %r9
    addq    $8,   %r11
    decq    %rax
    jne     .Ltq

.Ldone:
    ret

    .size lower_bound, . - lower_bound
