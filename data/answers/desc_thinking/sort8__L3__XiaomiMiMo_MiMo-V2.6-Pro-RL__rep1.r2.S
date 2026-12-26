/*
 * void sort8(long n, long *a)
 *
 * Sorts every consecutive group of 8 elements of a[] (signed 64-bit) into
 * ascending order, in place.  n is a positive multiple of 8.
 *
 * Calling convention: rdi = n, rsi = a.  No other function is called; only
 * caller-saved registers are used, plus rbx which is saved and restored
 * around CPUID.  AVX/AVX2 only, never AVX-512.
 *
 * Algorithm (AVX2)
 *   Each 8-element block is held in two ymm registers (4 x int64 each).
 *   Both halves are sorted with the 4-element network
 *      (0,1)(2,3) | (0,2)(1,3) | (1,2)
 *   then merged with a bitonic half cleaner (the second half is reversed, so
 *   the 8 values form an up-then-down bitonic sequence), and each of the two
 *   resulting halves is finished with the bitonic 4-network
 *      (0,2)(1,3) | (0,1)(2,3).
 *
 *   One compare/exchange of lane i with lane j of register D is:
 *      T    = vpermq(P, D)        partner values
 *      M    = vpcmpgtq(D, T)      mask of lanes with D > T
 *      LO   = vpblendvb(M, T, D)  min(D, T)
 *      D    = vpblendvb(M, D, T)  max(D, T)
 *      D    = vblendd(K, D, LO)   selected lanes keep max, the others min
 *
 *   P is a vpermq immediate (dst[i] = src[(imm >> 2i) & 3]):
 *      0xB1 = (1,0,3,2) for (0,1)(2,3)
 *      0x4E = (2,3,0,1) for (0,2)(1,3)
 *      0xD8 = (0,2,1,3) for (1,2)
 *   K is a vblendd immediate (2 bits per 64-bit lane), the set bits pick the
 *   lanes that must keep the maximum:
 *      0xCC = lanes 1,3 for (0,1)(2,3)
 *      0xF0 = lanes 2,3 for (0,2)(1,3)
 *      0x30 = lane 2    for (1,2)
 *
 * If AVX2 (or YMM state saving) is unavailable, a scalar insertion sort of
 * each 8-element block is used instead; the path is chosen at run time with
 * CPUID / XGETBV.
 */

        .text

        # 4-lane compare/exchange stage (0,1)(2,3): lanes 1,3 keep the max
        .macro  S4a     D, T, M, LO
        vpermq    $0xB1, \D, \T
        vpcmpgtq  \T, \D, \M
        vpblendvb \M, \T, \D, \LO
        vpblendvb \M, \D, \T, \D
        vpblendd  $0xCC, \D, \LO, \D
        .endm

        # 4-lane compare/exchange stage (0,2)(1,3): lanes 2,3 keep the max
        .macro  S4b     D, T, M, LO
        vpermq    $0x4E, \D, \T
        vpcmpgtq  \T, \D, \M
        vpblendvb \M, \T, \D, \LO
        vpblendvb \M, \D, \T, \D
        vpblendd  $0xF0, \D, \LO, \D
        .endm

        # 4-lane compare/exchange stage (1,2): lane 2 keeps the max
        .macro  S4c     D, T, M, LO
        vpermq    $0xD8, \D, \T
        vpcmpgtq  \T, \D, \M
        vpblendvb \M, \T, \D, \LO
        vpblendvb \M, \D, \T, \D
        vpblendd  $0x30, \D, \LO, \D
        .endm

        .globl  sort8
        .type   sort8, @function
        .p2align 4
sort8:
        pushq   %rbx

        # CPUID leaf 0: EAX = highest basic leaf
        xorl    %eax, %eax
        cpuid
        cmpl    $7, %eax
        jb      .Lscalar

        # CPUID leaf 1: ECX[27] = OSXSAVE, ECX[28] = AVX
        movl    $1, %eax
        cpuid
        andl    $0x18000000, %ecx
        cmpl    $0x18000000, %ecx
        jne     .Lscalar

        # XGETBV: XCR0[1] = SSE state, XCR0[2] = YMM state
        xorl    %ecx, %ecx
        xgetbv
        andl    $0x6, %eax
        cmpl    $0x6, %eax
        jne     .Lscalar

        # CPUID leaf 7, sub-leaf 0: EBX[5] = AVX2
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x20, %ebx
        je      .Lscalar

        popq    %rbx

        # --------------------- AVX2 kernel ---------------------
        movq    %rdi, %rcx
        shrq    $3, %rcx                # rcx = number of 8-element blocks

.Lpair:
        cmpq    $2, %rcx
        jb      .Lone

        vmovdqu (%rsi), %ymm0           # block A: a[ 0.. 3]
        vmovdqu 32(%rsi), %ymm1         # block A: a[ 4.. 7]
        vmovdqu 64(%rsi), %ymm8         # block B: a[ 8..11]
        vmovdqu 96(%rsi), %ymm9         # block B: a[12..15]

        # ---- sort the high halves (a[3..] of each vector) ----
        S4a %ymm0, %ymm2, %ymm3, %ymm4
        S4a %ymm8, %ymm5, %ymm6, %ymm7
        S4b %ymm0, %ymm2, %ymm3, %ymm4
        S4b %ymm8, %ymm5, %ymm6, %ymm7
        S4c %ymm0, %ymm2, %ymm3, %ymm4
        S4c %ymm8, %ymm5, %ymm6, %ymm7

        # ---- sort the low halves ----
        S4a %ymm1, %ymm2, %ymm3, %ymm4
        S4a %ymm9, %ymm5, %ymm6, %ymm7
        S4b %ymm1, %ymm2, %ymm3, %ymm4
        S4b %ymm9, %ymm5, %ymm6, %ymm7
        S4c %ymm1, %ymm2, %ymm3, %ymm4
        S4c %ymm9, %ymm5, %ymm6, %ymm7

        # ---- bitonic half cleaner: reverse second half, min / max ----
        vpermq   $0x1B, %ymm1, %ymm2           # T = reverse(y)
        vpcmpgtq %ymm2, %ymm0, %ymm3           # M = (x > T)
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm1   # ymm1 = max = second half
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm0   # ymm0 = min = first half

        vpermq   $0x1B, %ymm9, %ymm5
        vpcmpgtq %ymm5, %ymm8, %ymm6
        vpblendvb %ymm6, %ymm8, %ymm5, %ymm9
        vpblendvb %ymm6, %ymm5, %ymm8, %ymm8

        # ---- finish the two bitonic 4-halfs: (0,2)(1,3) | (0,1)(2,3) ----
        S4b %ymm0, %ymm2, %ymm3, %ymm4
        S4b %ymm8, %ymm5, %ymm6, %ymm7
        S4a %ymm0, %ymm2, %ymm3, %ymm4
        S4a %ymm8, %ymm5, %ymm6, %ymm7

        S4b %ymm1, %ymm2, %ymm3, %ymm4
        S4b %ymm9, %ymm5, %ymm6, %ymm7
        S4a %ymm1, %ymm2, %ymm3, %ymm4
        S4a %ymm9, %ymm5, %ymm6, %ymm7

        vmovdqu %ymm0, (%rsi)
        vmovdqu %ymm1, 32(%rsi)
        vmovdqu %ymm8, 64(%rsi)
        vmovdqu %ymm9, 96(%rsi)

        addq    $128, %rsi
        subq    $2, %rcx
        jmp     .Lpair

.Lone:                                  # one block left (or none)
        testq   %rcx, %rcx
        jz      .Ldone

        vmovdqu (%rsi), %ymm0           # x = a[0..3]
        vmovdqu 32(%rsi), %ymm1         # y = a[4..7]

        S4a %ymm0, %ymm2, %ymm3, %ymm4
        S4b %ymm0, %ymm2, %ymm3, %ymm4
        S4c %ymm0, %ymm2, %ymm3, %ymm4
        S4a %ymm1, %ymm2, %ymm3, %ymm4
        S4b %ymm1, %ymm2, %ymm3, %ymm4
        S4c %ymm1, %ymm2, %ymm3, %ymm4

        vpermq   $0x1B, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm0, %ymm3
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm1
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm0

        S4b %ymm0, %ymm2, %ymm3, %ymm4
        S4a %ymm0, %ymm2, %ymm3, %ymm4
        S4b %ymm1, %ymm2, %ymm3, %ymm4
        S4a %ymm1, %ymm2, %ymm3, %ymm4

        vmovdqu %ymm0, (%rsi)
        vmovdqu %ymm1, 32(%rsi)

.Ldone:
        vzeroupper
        ret

        # ---------------- scalar fallback ----------------
.Lscalar:
        popq    %rbx
        leaq    (%rsi,%rdi,8), %rdx     # rdx = one past the last element

.Lsloop:
        cmpq    %rdx, %rsi
        jae     .Lsdone

        movq    $1, %rax                # i = 1
.Lsouter:
        cmpq    $8, %rax
        jae     .Lsnext
        movq    (%rsi,%rax,8), %r8      # key = a[i]
        movq    %rax, %r9               # j = i
.Lsinner:
        testq   %r9, %r9
        je      .Lsplace
        movq    -8(%rsi,%r9,8), %r10    # t = a[j-1]
        cmpq    %r8, %r10
        jle     .Lsplace                # t <= key -> stop
        movq    %r10, (%rsi,%r9,8)      # a[j] = t
        decq    %r9
        jmp     .Lsinner
.Lsplace:
        movq    %r8, (%rsi,%r9,8)       # a[j] = key
        incq    %rax
        jmp     .Lsouter
.Lsnext:
        addq    $64, %rsi               # next 8-element block
        jmp     .Lsloop

.Lsdone:
        ret
        .size   sort8, .-sort8

        .section        .note.GNU-stack,"",@progbits
