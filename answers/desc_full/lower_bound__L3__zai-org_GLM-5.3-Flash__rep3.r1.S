/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * System V AMD64: n = %rdi, sorted = %rsi, q = %rdx, keys = %rcx, idx = %r8
 *
 * For every key finds the index of the first element of sorted[] that is
 * >= key (or n if none) and stores it in idx[].
 *
 * Strategy:
 *  - Fast path: AVX2 gathers, two independent batches of 4 keys (8 keys per
 *    level) running a branchless binary search (LLVM-style lo/len formulation):
 *
 *        lo = 0; len = n;
 *        while (len) {
 *            half = len / 2;
 *            if (sorted[lo+half] < key) { lo += half+1; len -= half+1; }
 *            else len = half;
 *        }
 *        idx = lo;
 *
 *    Per-lane "len == 0" is masked out with the gather mask, so no lane ever
 *    touches memory and converged lanes simply freeze.  The loop exits when
 *    all lanes have len == 0 (accumulated + vptest), bounded above by
 *    bsr(n)+1 iterations.
 *  - The vector path requires n <= 2^28 so that the qword VSIB gather index
 *    (mid*8) always fits comfortably and no address calc can go wrong.
 *    Otherwise (and for the q%4 leftover keys) a fully branchless scalar
 *    binary search is used.
 */

    .text
    .globl lower_bound
    .type  lower_bound, @function
    .p2align 4
lower_bound:
    push %rbx
    push %r12
    push %r13

    /* r9 = q % 4 (leftover keys), r10 = q / 4 (full 4-key batches) */
    mov  %rdx, %r9
    and  $3, %r9
    mov  %rdx, %r10
    shr  $2, %r10

    test %r10, %r10
    jz   .Lscalar_tail              /* fewer than 4 keys: all scalar */

    cmp  $0x10000000, %rdi          /* sanity bound for the vector path */
    ja   .Lscalar_all

    /* step budget = bsr(n) + 1: guarantees len == 0 for every lane */
    bsr  %rdi, %r11
    inc  %r11

    /* ymm6 = 0, ymm7 = +1 (used constants; ymm6 also zero-source for compares) */
    vpxor   %ymm6, %ymm6, %ymm6
    vpcmpeqq %ymm7, %ymm7, %ymm7    /* ymm7 = -1 */
    vpsubq  %ymm7, %ymm6, %ymm7     /* ymm7 = 0 - (-1) = +1 */

    .p2align 4
.Lbatch:
    /* load 8 keys, reset lane state */
    vmovdqu  (%rcx), %ymm2          /* keyA */
    vmovdqu 32(%rcx), %ymm5         /* keyB */
    vpxor   %ymm0, %ymm0, %ymm0     /* loA = 0 */
    vpxor   %ymm3, %ymm3, %ymm3     /* loB = 0 */
    vpbroadcastq %rdi, %ymm1        /* lenA = n */
    vpbroadcastq %rdi, %ymm4        /* lenB = n */
    mov  %r11, %rdx                 /* level budget */
    .p2align 4
.Llevel:
    vpxor   %ymm8, %ymm8, %ymm8     /* activity accumulator: -(lenA+lenB) */

    /* ---------------- batch A ---------------- */
    vpsrlq  $1, %ymm1, %ymm9        /* half  = len >> 1                     */
    vpaddq  %ymm9, %ymm0, %ymm10    /* mid   = lo + half                    */
    vpaddq  %ymm7, %ymm10, %ymm12   /* A     = mid + 1                      */
    vpsubq  %ymm0, %ymm12, %ymm13   /* t     = A - lo      (= half + 1)     */
    vpsubq  %ymm13, %ymm1, %ymm11   /* B     = len - t                      */
    vpsllq  $3, %ymm10, %ymm10      /* mid * 8 (byte offset)                */
    vpcmpgtq %ymm6, %ymm1, %ymm13   /* act = (len > 0)                      */
    /* gather sorted[mid] only on active lanes: VPGATHERQQ takes qword
       indices in a ymm register (VSIB type vm64y) */
    vpgatherqq %ymm13, (%rsi,%ymm10,1), %ymm14
    vpcmpgtq %ymm14, %ymm2, %ymm10  /* cond = key > sorted[mid]             */
    vpand   %ymm13, %ymm10, %ymm10  /* cond &= act (inactive lanes frozen)  */
    vblendvpd %ymm10, %ymm12, %ymm0, %ymm0   /* lo  = cond ? A   : lo       */
    vblendvpd %ymm10, %ymm11, %ymm9, %ymm1   /* len = cond ? B   : half     */
    vpsubq  %ymm1, %ymm8, %ymm8     /* accumulate new lenA                  */

    /* ---------------- batch B ---------------- */
    vpsrlq  $1, %ymm4, %ymm9
    vpaddq  %ymm9, %ymm3, %ymm10
    vpaddq  %ymm7, %ymm10, %ymm12
    vpsubq  %ymm3, %ymm12, %ymm13
    vpsubq  %ymm13, %ymm4, %ymm11
    vpsllq  $3, %ymm10, %ymm10
    vpcmpgtq %ymm6, %ymm4, %ymm13
    vpgatherqq %ymm13, (%rsi,%ymm10,1), %ymm14
    vpcmpgtq %ymm14, %ymm5, %ymm10
    vpand   %ymm13, %ymm10, %ymm10
    vblendvpd %ymm10, %ymm12, %ymm3, %ymm3
    vblendvpd %ymm10, %ymm11, %ymm9, %ymm4
    vpsubq  %ymm4, %ymm8, %ymm8     /* accumulate new lenB                  */

    vptest  %ymm8, %ymm8
    jz      .Llevel_done            /* all lanes have len == 0: finished    */
    dec     %rdx
    jnz     .Llevel
.Llevel_done:
    vmovdqu %ymm0,  (%r8)           /* results (lo) for keys 0..3 */
    vmovdqu %ymm3, 32(%r8)          /* results (lo) for keys 4..7 */
    add     $64, %rcx
    add     $64, %r8
    dec     %r10
    jnz     .Lbatch

    /* ---- scalar loop over the q % 4 leftover keys (r9 of them) ---- */
.Louter:
    test    %r9, %r9
    jz      .Ldone
    mov     (%rcx), %rbx            /* key                                  */
    xor     %eax, %eax              /* lo = 0                               */
    mov     %rdi, %r10              /* len = n                              */
    .p2align 4
.Ls_level:
    /* same branchless formulation as the vector path:
     *   half = len >> 1; mid = lo + half;
     *   if (sorted[mid] < key) { lo = mid+1; len -= mid+1; }
     *   else len = half;
     */
    mov     %r10, %r11
    shr     $1, %r11                /* half                                 */
    add     %rax, %r11              /* mid = lo + half                      */
    lea     1(%r11), %r12           /* new lo candidate = mid + 1           */
    mov     %r10, %r13
    sub     %r12, %r13              /* new len candidate = len - (mid+1)    */
    shr     $1, %r10                /* new len candidate = half             */
    cmp     %rbx, (%rsi,%r11,8)     /* flags: sorted[mid] - key             */
    cmovl   %r12, %rax              /* sorted[mid] < key ? mid+1 : lo       */
    cmovl   %r13, %r10              /* sorted[mid] < key ? len-(mid+1) : half */
    test    %r10, %r10
    jnz     .Ls_level
    mov     %rax, (%r8)             /* first index with sorted[] >= key     */
    add     $8, %r8
    add     $8, %rcx
    dec     %r9
    jnz     .Louter
.Ldone:
    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    /* vector path unusable: all q keys go through the scalar search */
.Lscalar_all:
    mov     %r10, %r11
    shl     $2, %r11
    add     %r11, %r9               /* 4*(q/4) + (q%4) = q */
    jmp     .Louter

.Lscalar_tail:
    jmp     .Louter

    .size lower_bound, .-lower_bound
