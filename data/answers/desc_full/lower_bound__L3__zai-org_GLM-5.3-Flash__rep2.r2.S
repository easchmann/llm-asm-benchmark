/* lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * AT&T syntax, System V AMD64 ABI.
 * rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Strategy: process 4 keys at a time with a branchless, fixed-iteration-count
 * binary search using AVX2 (one search per 64-bit lane).  After
 * K = bit_length(n) = floor(log2(n)) + 1 iterations every lane is finished
 * (each iteration maps an interval of size s to at most floor(s/2), and
 * 2^K > n).  A converged lane stays converged: mid == lo, and since
 * sorted[lo] >= key there, the compare keeps the state unchanged, so no
 * "done" freeze mask is needed.  mid is clamped to n-1 so the stack-assisted
 * loads never touch sorted[n] (only relevant for lanes finished at hi=n).
 *
 * The value loads sorted[mid] are done with 4 scalar loads through 32 bytes
 * of stack scratch (no gather instruction needed).  Only ymm0-7 are used,
 * all of which are caller-saved under the System V ABI.
 *
 * Stack: 32 bytes scratch for mid/value staging + 8 bytes for n.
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

        test    %edi, %edi
        jz      .Ltail

        /* ---- vector loop: 4 keys per iteration ---- */
        .p2align 4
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
        /* clamp mid to at most n-1 (only lanes finished at hi=n can exceed) */
        lea     -1(%r9), %rax
        vmovq   %rax, %xmm4
        vpbroadcastq %xmm4, %ymm4       /* n-1 */
        vpcmpgtq %ymm4, %ymm3, %ymm5    /* mask = (mid > n-1) */
        vpxor   %ymm4, %ymm3, %ymm6     /* mid ^ (n-1) */
        vpand   %ymm5, %ymm6, %ymm6     /* & mask */
        vpxor   %ymm6, %ymm3, %ymm3     /* mid = mid ^ ((mid^(n-1))&mask) */
        /* mid is now in bounds for every lane */
        mov     $1, %eax
        vmovq   %rax, %xmm4
        vpbroadcastq %xmm4, %ymm4       /* one */
        /* stack-assisted load of sorted[mid] for the 4 lanes */
        vmovdqu %ymm3, (%rsp)
        mov     (%rsp), %rax
        mov     (%rsi,%rax,8), %rax
        mov     %rax, (%rsp)
        mov     8(%rsp), %rax
        mov     (%rsi,%rax,8), %rax
        mov     %rax, 8(%rsp)
        mov     16(%rsp), %rax
        mov     (%rsi,%rax,8), %rax
        mov     %rax, 16(%rsp)
        mov     24(%rsp), %rax
        mov     (%rsi,%rax,8), %rax
        mov     %rax, 24(%rsp)
        vmovdqu (%rsp), %ymm4           /* val = sorted[mid] per lane */
        /* mid stays in ymm3; lo in ymm1; hi in ymm2; keys in ymm0 */
        vpcmpgtq %ymm4, %ymm0, %ymm5    /* c = (key > val) */
        /* lo' = c ? mid+1 : lo */
        vpaddq  %ymm4, %ymm3, %ymm6     /* mid + 1 */
        vpxor   %ymm1, %ymm6, %ymm7     /* (mid+1) ^ lo */
        vpand   %ymm5, %ymm7, %ymm7     /* c & ((mid+1)^lo) */
        vpxor   %ymm7, %ymm1, %ymm1     /* lo = lo ^ that */
        /* hi' = c ? hi : mid */
        vpxor   %ymm2, %ymm3, %ymm6     /* hi ^ mid */
        vpandn  %ymm6, %ymm5, %ymm6     /* ~c & (hi^mid) */
        vpxor   %ymm6, %ymm2, %ymm2     /* hi = hi ^ that */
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
        .p2align 4
.Lkey:
        mov     (%rcx), %rax            /* key */
        xor     %edi, %edi              /* lo = 0 */
        mov     32(%rsp), %r10          /* hi = n */
.Lbs:
        lea     (%rdi,%r10), %r11       /* lo + hi */
        shr     $1, %r11                /* mid (< n, since prior lo < hi) */
        mov     (%rsi,%r11,8), %r9      /* val = sorted[mid] */
        cmp     %rax, %r9               /* flags on val - key */
        lea     1(%r11), %r9d           /* mid+1 */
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

/* Section-type note for native ELF toolchains (optional symbols). */
