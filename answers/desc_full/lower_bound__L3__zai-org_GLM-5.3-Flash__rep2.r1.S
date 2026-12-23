/* lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * AT&T syntax, System V AMD64 ABI.
 * rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Strategy: process 4 keys at a time with a branchless, fixed-iteration-count
 * binary search using AVX2 (one search per 64-bit lane).  The interval
 * [lo,hi) per lane is guaranteed to shrink to empty after
 * K = bit_length(n) = floor(log2(n)) + 1 iterations, since every iteration
 * maps an interval of size s to at most floor(s/2).  Finished lanes hold
 * lo == hi; they are detected ("done" mask) and frozen so extra iterations
 * cannot corrupt them, and mid is clamped to n-1 so the stack-assisted
 * loads never touch sorted[n].
 *
 * Scalar (cmov) binary search handles the q % 4 leftover keys.
 * Stack: 32 bytes scratch for the strided value loads + 8 bytes for n.
 */
        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4
lower_bound:
        sub     $40, %rsp

        mov     %rdi, %r9               /* r9 = n */
        mov     %r9, 32(%rsp)           /* stash n for the scalar tail loop */
        mov     %rdx, %rdi              /* rdi = q */
        shr     $2, %rdi                /* rdi = number of 4-key groups */
        and     $3, %edx                /* edx = leftover key count (0..3) */

        bsr     %r9, %r10               /* index of highest set bit of n */
        inc     %r10d                   /* r10d = K = bit length of n */

        mov     $1, %eax
        vmovq   %rax, %xmm8
        vpbroadcastq %xmm8, %ymm8       /* ymm8 = one */
        lea     -1(%r9), %rax
        vmovq   %rax, %xmm9
        vpbroadcastq %xmm9, %ymm9         /* ymm9 = n-1 */

        test    %edi, %edi
        jz      .Ltail

        /* ---- vector loop: 4 keys per iteration ---- */
.Lgroup:
        vmovdqu (%rcx), %ymm0           /* keys[0..3] */
        add     $32, %rcx
        vpxor   %xmm1, %xmm1, %xmm1     /* lo = 0 */
        vmovq   %r9, %xmm2
        vpbroadcastq %xmm2, %ymm2       /* hi = n */
        mov     %r10d, %r11d            /* inner counter = K */

.Lvec:
        vpaddq  %ymm2, %ymm1, %ymm3     /* lo + hi */
        vpsrlq  $1, %ymm3, %ymm3        /* mid = (lo+hi)>>1 */
        /* clamp mid to at most n-1 (only finished lanes can exceed) */
        vpcmpgtq %ymm9, %ymm3, %ymm10   /* mask = (mid > n-1) */
        vpxor   %ymm9, %ymm3, %ymm11
        vpand   %ymm10, %ymm11, %ymm11
        vpxor   %ymm11, %ymm3, %ymm3    /* mid = mid ^ ((mid^(n-1)) & mask) */
        /* done-mask: lanes whose interval is already empty (lo == hi) */
        vpcmpeqq %ymm2, %ymm1, %ymm6
        /* gather sorted[mid] for the 4 lanes via stack scratch */
        vmovdqu %ymm3, (%rsp)
        vmovdqu (%rsp), %xmm4
        vmovdqu 16(%rsp), %xmm5
        /* insert lanes 2,3 into the high half: with imm=0 the low half
           keeps ymm4's low lane values and the high half comes from xmm5 */
        vinserti128 $0, %xmm5, %ymm4, %ymm4     /* val = sorted[mid] */
        /* go-right mask: val < key (signed) */
        vpcmpgtq %ymm4, %ymm0, %ymm5    /* c = (key > val) */
        vpand   %ymm6, %ymm5, %ymm10    /* c & done */
        vpxor   %ymm10, %ymm5, %ymm5    /* f = c & ~done (frozen lanes inert) */
        vpaddq  %ymm8, %ymm3, %ymm4     /* mid+1 */
        vpxor   %ymm1, %ymm4, %ymm10    /* (mid+1) ^ lo */
        vpand   %ymm5, %ymm10, %ymm10
        vpxor   %ymm10, %ymm1, %ymm1    /* lo = f ? mid+1 : lo */
        /* hi-mask: keep hi where f|done, else set hi = mid */
        vpor    %ymm6, %ymm5, %ymm10
        vpxor   %ymm2, %ymm3, %ymm11    /* hi ^ mid */
        vpand   %ymm10, %ymm11, %ymm11
        vpxor   %ymm11, %ymm3, %ymm2    /* hi = (f|done) ? hi : mid */
        dec     %r11d
        jnz     .Lvec

        vmovdqu %ymm1, (%r8)            /* lower bound = lo */
        add     $32, %r8
        dec     %edi
        jnz     .Lgroup

        /* ---- scalar tail: q % 4 keys ---- */
.Ltail:
        test    %edx, %edx
        jz      .Ldone
.Lkey:
        mov     (%rcx), %rax            /* key */
        xor     %edi, %edi              /* lo = 0 */
        mov     32(%rsp), %r10          /* hi = n */
.Lbs:
        lea     (%rdi,%r10), %r11       /* lo + hi */
        shr     $1, %r11                /* mid */
        mov     (%rsi,%r11,8), %r9      /* val = sorted[mid] */
        cmp     %rax, %r9               /* flags on val - key */
        lea     1(%r11), %r9d           /* mid+1 (32-bit so cmov width matches) */
        cmovl   %r9d, %edi              /* val < key  -> lo = mid+1 */
        cmovge  %r11, %r10              /* val >= key -> hi = mid */
        cmp     %rdi, %r10
        ja      .Lbs
        mov     %rdi, (%r8)
        add     $8, %rcx
        add     $8, %r8
        dec     %edx
        jnz     .Lkey

.Ldone:
        add     $40, %rsp
        ret
        .size   lower_bound, .-lower_bound
