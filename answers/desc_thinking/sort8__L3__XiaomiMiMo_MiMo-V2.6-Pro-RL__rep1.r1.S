/*
 * void sort8(long n, long *a)
 *
 * Sorts every consecutive group of 8 elements of a[] (signed 64-bit) into
 * ascending order, in place.  n is a positive multiple of 8.
 *
 * No other function is called, no callee-saved register is modified.
 * No AVX-512 (EVEX) instruction is used -- AVX/AVX2 only.
 *
 * AVX2 kernel:
 *   Each 8-element block is held in two 256-bit registers (4 x int64 each).
 *   Both halves are sorted with the 5-comparator network
 *       (0,1)(2,3) | (0,2)(1,3) | (1,2)
 *   and merged with a bitonic half-cleaner: the second half is reversed so
 *   that the 8 values are bitonic (x asc, r desc), lane-wise min/max gives
 *   two bitonic halves, and each half is finished with the bitonic 4-sort
 *       (0,2)(1,3) | (0,1)(2,3).
 *
 * A compare/exchange of two lanes of register V, where the vpermq
 * permutation P brings the partner value into every lane and the vblendd
 * mask B selects the lanes that must receive the larger value:
 *       T  = vpermq(P, V)            /* partner values            */
 *       M  = vpcmpgtq(V, T)          /* signed 64-bit lanes       */
 *       lo = vpblendvb(M, T, V)      /* min                       */
 *       hi = vpblendvb(M, V, T)      /* max                       */
 *       V  = vpblendd(B, hi, lo)
 *
 * vpermq immediate (dst[i] = src[(imm >> 2i) & 3]):
 *       0xB1 = (1,0,3,2)   0x4E = (2,3,0,1)
 *       0xD8 = (0,2,1,3)   0x1B = (3,2,1,0)
 * vblendd bits refer to dwords (2 bits per 64-bit lane):
 *       0xCC = lanes 1,3   0xF0 = lanes 2,3   0x30 = lane 2
 *
 * If AVX2 (or OS YMM state saving) is unavailable, the same work is done
 * with a plain integer insertion sort of each 8-element block; the path is
 * picked at run time via CPUID / XGETBV.  %rbx (not caller-saved) is saved
 * around CPUID, everything else used is caller-saved or volatile.
 */

        .text

        /* compare/exchange of two lanes of \reg (scratches ymm2,5,6,7) */
        .macro  CXCHG   reg, perm, mask
        vpermq   $\perm, \reg, %ymm2
        vpcmpgtq %ymm2, \reg, %ymm5
        vpblendvb %ymm5, %ymm2, \reg, %ymm6      /* lo = min */
        vpblendvb %ymm5, \reg, %ymm2, %ymm7      /* hi = max */
        vpblendd  $\mask, %ymm7, %ymm6, \reg
        .endm

        .globl  sort8
        .type   sort8, @function
        .p2align 4
sort8:
        pushq   %rbx

        /* CPUID.0 : max basic leaf must be >= 7 */
        xorl    %eax, %eax
        cpuid
        cmpl    $7, %eax
        jb      .Lscalar

        /* CPUID.1 : ECX[27] = OSXSAVE, ECX[28] = AVX */
        movl    $1, %eax
        cpuid
        movl    %ecx, %eax
        andl    $0x18000000, %eax
        cmpl    $0x18000000, %eax
        jne     .Lscalar

        /* XGETBV : XCR0[1] = SSE state, XCR0[2] = YMM state */
        xorl    %ecx, %ecx
        xgetbv
        andl    $0x6, %eax
        cmpl    $0x6, %eax
        jne     .Lscalar

        /* CPUID.7.0 : EBX[5] = AVX2 */
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x20, %ebx
        je      .Lscalar

        popq    %rbx

        /* ---------------- AVX2 kernel ---------------- */
        leaq    (%rsi,%rdi,8), %rdx     /* rdx = one past the last element */
        cmpq    %rdx, %rsi
        jae     .Lvdone

        .p2align 4
.Lvblock:
        vmovdqu (%rsi), %ymm0           /* x = a[0..3] */
        vmovdqu 32(%rsi), %ymm1         /* y = a[4..7] */

        /* ---- sort x : (0,1)(2,3) | (0,2)(1,3) | (1,2) ---- */
        CXCHG   %ymm0, 0xB1, 0xCC
        CXCHG   %ymm0, 0x4E, 0xF0
        CXCHG   %ymm0, 0xD8, 0x30                       /* x sorted */

        /* ---- sort y : (0,1)(2,3) | (0,2)(1,3) | (1,2) ---- */
        CXCHG   %ymm1, 0xB1, 0xCC
        CXCHG   %ymm1, 0x4E, 0xF0
        CXCHG   %ymm1, 0xD8, 0x30                       /* y sorted */

        /* ---- bitonic half cleaner: x asc, reverse(y) desc ---- */
        vpermq  $0x1B, %ymm1, %ymm2     /* r = (y3,y2,y1,y0) */
        vpcmpgtq %ymm2, %ymm0, %ymm5    /* M = (x > r) per lane */
        vpblendvb %ymm5, %ymm2, %ymm0, %ymm3    /* u = min(x,r) */
        vpblendvb %ymm5, %ymm0, %ymm2, %ymm4    /* v = max(x,r) */

        /* ---- sort u, v (bitonic 4) : (0,2)(1,3) | (0,1)(2,3) ---- */
        CXCHG   %ymm3, 0x4E, 0xF0
        CXCHG   %ymm3, 0xB1, 0xCC                       /* u sorted */

        CXCHG   %ymm4, 0x4E, 0xF0
        CXCHG   %ymm4, 0xB1, 0xCC                       /* v sorted */

        vmovdqu %ymm3, (%rsi)           /* a[0..3] */
        vmovdqu %ymm4, 32(%rsi)         /* a[4..7] */

        addq    $64, %rsi
        cmpq    %rdx, %rsi
        jb      .Lvblock

.Lvdone:
        vzeroupper
        ret

        /* ---------------- integer fallback ---------------- */
.Lscalar:
        popq    %rbx
        leaq    (%rsi,%rdi,8), %rdx     /* rdx = one past the last element */
        cmpq    %rdx, %rsi
        jae     .Lsdone

.Lsblock:                               /* insertion sort a[0..7] at %rsi */
        movq    $1, %rax                /* i = 1 */
.Lsouter:
        cmpq    $8, %rax
        jae     .Lsnext
        movq    (%rsi,%rax,8), %r8      /* key = a[i] */
        movq    %rax, %r9               /* j = i */
.Lsinner:
        testq   %r9, %r9
        je      .Lsplace
        movq    -8(%rsi,%r9,8), %r10    /* t = a[j-1] */
        cmpq    %r8, %r10
        jle     .Lsplace                /* t <= key  -> stop */
        movq    %r10, (%rsi,%r9,8)      /* a[j] = t */
        decq    %r9
        jmp     .Lsinner
.Lsplace:
        movq    %r8, (%rsi,%r9,8)       /* a[j] = key */
        incq    %rax
        jmp     .Lsouter
.Lsnext:
        addq    $64, %rsi
        cmpq    %rdx, %rsi
        jb      .Lsblock

.Lsdone:
        ret
        .size   sort8, .-sort8

        .section        .note.GNU-stack,"",@progbits
