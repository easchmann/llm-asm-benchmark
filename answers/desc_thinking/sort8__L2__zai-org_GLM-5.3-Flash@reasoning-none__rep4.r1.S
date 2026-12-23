/* sort8.S — ascending in-place sort of every group of 8 consecutive longs.
 *
 * void sort8(long n, long *a)          SysV x86-64: rdi = n, rsi = a.
 *
 * Every group of 8 consecutive elements is sorted with the 19-comparator
 * Batcher odd-even mergesort network:
 *
 *   (0,1)(2,3)(4,5)(6,7) | (0,2)(1,3)(4,6)(5,7) | (1,2)(5,6) |
 *   (0,4)(1,5)(2,6)(3,7) | (2,4)(3,5) | (1,2)(3,4)(5,6)
 *
 * 4 groups (256 bytes) at a time go through vector registers: the block is
 * transposed so that %ymm_i holds element i of all 4 groups ("columns"),
 * the network runs lane-wise (one vector compare-exchange per comparator:
 * lane g sorts group g), and the result is transposed back and stored.
 * The remaining 1..3 groups are sorted by a scalar version of the same
 * network, which is also used when the array spans fewer than 4 groups.
 *
 * Uses only SSE2/AVX/AVX2 instructions, no calls, no AVX-512.
 * Clobbers rax..r11 and all ymm (all caller-saved); saves/restores rbx/rbp.
 */

        .text
        .globl  sort8
        .type   sort8, @function

/* VPX p,q : vector compare-exchange of columns p and q.
 * Per 64-bit lane: if lane(p) > lane(q), exchange them, so afterwards
 * lane(p) <= lane(q).  min goes to %ymm\p, max to %ymm\q (ascending).
 * Conditional swap via x ^= (x ^ y) & mask keeps every step but
 * vpcmpgtq commutative, so the min/max cannot get swapped unnoticed.
 * vpcmpgtq compares like "cmp": "vpcmpgtq Q, P" masks where P > Q. */
.macro  VPX p, q
        vpcmpgtq    %ymm\q, %ymm\p, %ymm12      /* mask = (p > q) */
        vpxor       %ymm\q, %ymm\p, %ymm13      /* d = p ^ q      */
        vpand       %ymm12, %ymm13, %ymm13      /* d &= mask      */
        vpxor       %ymm13, %ymm\p, %ymm\p      /* p = min(p, q)  */
        vpxor       %ymm13, %ymm\q, %ymm\q      /* q = max(p, q)  */
.endm

/* SPX a,b : scalar compare-exchange of two GPRs; min -> a, max -> b. */
.macro  SPX a, b
        mov     %\a, %rsi
        cmp     %\b, %rsi
        cmovg   %\b, %\a
        cmovg   %rsi, %\b
.endm

/* VLOADTRANS: load 4 groups (256 bytes at (%rsi)) and transpose to columns.
 * After it, %ymm_i holds element i of groups 0..3 (and %ymm8..13 scratch). */
.macro  VLOADTRANS
        vmovdqu     (%rsi),      %ymm0          /* g0 e0-3 */
        vmovdqu     32(%rsi),    %ymm1          /* g0 e4-7 */
        vmovdqu     64(%rsi),    %ymm2          /* g1 e0-3 */
        vmovdqu     96(%rsi),    %ymm3          /* g1 e4-7 */
        vmovdqu     128(%rsi),   %ymm4          /* g2 e0-3 */
        vmovdqu     160(%rsi),   %ymm5          /* g2 e4-7 */
        vmovdqu     192(%rsi),   %ymm6          /* g3 e0-3 */
        vmovdqu     224(%rsi),   %ymm7          /* g3 e4-7 */
        /* pair up (g0,g2) and (g1,g3) half-rows */
        vperm2i128  $0x20, %ymm5,  %ymm1,  %ymm8     /* g0:4,5 | g2:4,5 */
        vperm2i128  $0x31, %ymm5,  %ymm1,  %ymm9     /* g0:6,7 | g2:6,7 */
        vperm2i128  $0x20, %ymm7,  %ymm3,  %ymm10    /* g1:4,5 | g3:4,5 */
        vperm2i128  $0x31, %ymm7,  %ymm3,  %ymm11    /* g1:6,7 | g3:6,7 */
        vperm2i128  $0x20, %ymm4,  %ymm0,  %ymm12    /* g0:0,1 | g2:0,1 */
        vperm2i128  $0x31, %ymm4,  %ymm0,  %ymm13    /* g0:2,3 | g2:2,3 */
        vperm2i128  $0x20, %ymm6,  %ymm2,  %ymm0     /* g1:0,1 | g3:0,1 */
        vperm2i128  $0x31, %ymm6,  %ymm2,  %ymm3     /* g1:2,3 | g3:2,3 */
        /* columns 4..7 */
        vpunpcklqdq %ymm10, %ymm8,  %ymm4            /* c4 */
        vpunpckhqdq %ymm10, %ymm8,  %ymm5            /* c5 */
        vpunpcklqdq %ymm11, %ymm9,  %ymm6            /* c6 */
        vpunpckhqdq %ymm11, %ymm9,  %ymm7            /* c7 */
        /* columns 0..3 (c1/c2 before c0/c3: c0,c3 overwrite E,E') */
        vpunpckhqdq %ymm0,  %ymm12, %ymm1            /* c1 */
        vpunpcklqdq %ymm0,  %ymm12, %ymm0            /* c0 */
        vpunpcklqdq %ymm3,  %ymm13, %ymm2            /* c2 */
        vpunpckhqdq %ymm3,  %ymm13, %ymm3            /* c3 */
.endm

/* VSTORETRANS: transpose the columns back to rows and store at (%rsi). */
.macro  VSTORETRANS
        vpunpcklqdq %ymm1, %ymm0, %ymm8     /* g0:0,1 | g2:0,1 */
        vpunpckhqdq %ymm1, %ymm0, %ymm9     /* g1:0,1 | g3:0,1 */
        vpunpcklqdq %ymm3, %ymm2, %ymm10    /* g0:2,3 | g2:2,3 */
        vpunpckhqdq %ymm3, %ymm2, %ymm11    /* g1:2,3 | g3:2,3 */
        vperm2i128  $0x20, %ymm10, %ymm8,  %ymm0     /* g0 e0-3 */
        vperm2i128  $0x31, %ymm10, %ymm8,  %ymm1     /* g2 e0-3 */
        vperm2i128  $0x20, %ymm11, %ymm9,  %ymm2     /* g1 e0-3 */
        vperm2i128  $0x31, %ymm11, %ymm9,  %ymm3     /* g3 e0-3 */
        vpunpcklqdq %ymm5, %ymm4, %ymm8     /* g0:4,5 | g2:4,5 */
        vpunpckhqdq %ymm5, %ymm4, %ymm9     /* g1:4,5 | g3:4,5 */
        vpunpcklqdq %ymm7, %ymm6, %ymm10    /* g0:6,7 | g2:6,7 */
        vpunpckhqdq %ymm7, %ymm6, %ymm11    /* g1:6,7 | g3:6,7 */
        vperm2i128  $0x20, %ymm10, %ymm8,  %ymm6     /* g0 e4-7 */
        vperm2i128  $0x31, %ymm10, %ymm8,  %ymm7     /* g2 e4-7 */
        vperm2i128  $0x20, %ymm11, %ymm9,  %ymm4     /* g1 e4-7 */
        vperm2i128  $0x31, %ymm11, %ymm9,  %ymm5     /* g3 e4-7 */

        vmovdqu     %ymm0, (%rsi)
        vmovdqu     %ymm6, 32(%rsi)
        vmovdqu     %ymm2, 64(%rsi)
        vmovdqu     %ymm4, 96(%rsi)
        vmovdqu     %ymm1, 128(%rsi)
        vmovdqu     %ymm7, 160(%rsi)
        vmovdqu     %ymm3, 192(%rsi)
        vmovdqu     %ymm5, 224(%rsi)
.endm

sort8:
        mov     %rdi, %r8
        shr     $3, %r8                 /* r8 = number of 8-element groups */
        mov     %r8, %r9
        shr     $2, %r9                 /* r9 = full 4-group blocks */
        and     $3, %r8                 /* r8 = leftover groups (0..3) */

        test    %r9, %r9
        jz      .Lscalar

        shl     $8, %r9                 /* bytes covered by the full blocks */
        lea     (%rsi, %r9), %rdi       /* rdi = end of vector-sorted part */

.Lvloop:
        cmp     %rdi, %rsi
        jae     .Lscalar                /* leftover groups (possibly 0) */
        VLOADTRANS
        VPX 0, 1
        VPX 2, 3
        VPX 4, 5
        VPX 6, 7
        VPX 0, 2
        VPX 1, 3
        VPX 4, 6
        VPX 5, 7
        VPX 1, 2
        VPX 5, 6
        VPX 0, 4
        VPX 1, 5
        VPX 2, 6
        VPX 3, 7
        VPX 2, 4
        VPX 3, 5
        VPX 1, 2
        VPX 3, 4
        VPX 5, 6
        VSTORETRANS
        add     $256, %rsi
        jmp     .Lvloop

/* Scalar path: sorts 1..3 leftover groups at (%rsi) (or everything when the
 * whole array is shorter than 4 groups).  Entry: %rsi = first group,
 * %r8 = number of groups left (may be 0). */
.Lscalar:
        vzeroupper
        push    %rbx
        push    %rbp
        mov     %r8, %rbp
        test    %rbp, %rbp
        jz      .Lspop
        mov     %rsi, %rbx
.Lsloop:
        mov     (%rbx),   %rdi          /* c0 */
        mov     8(%rbx),  %r8           /* c1 */
        mov     16(%rbx), %r9           /* c2 */
        mov     24(%rbx), %r10          /* c3 */
        mov     32(%rbx), %r11          /* c4 */
        mov     40(%rbx), %rax          /* c5 */
        mov     48(%rbx), %rcx          /* c6 */
        mov     56(%rbx), %rdx          /* c7 */

        SPX rdi, r8                     /* (0,1) */
        SPX r9,  r10                    /* (2,3) */
        SPX r11, rax                    /* (4,5) */
        SPX rcx, rdx                    /* (6,7) */
        SPX rdi, r9                     /* (0,2) */
        SPX r8,  r10                    /* (1,3) */
        SPX r11, rcx                    /* (4,6) */
        SPX rax, rdx                    /* (5,7) */
        SPX r8,  r9                     /* (1,2) */
        SPX rax, rcx                    /* (5,6) */
        SPX rdi, r11                    /* (0,4) */
        SPX r8,  rax                    /* (1,5) */
        SPX r9,  rcx                    /* (2,6) */
        SPX r10, rdx                    /* (3,7) */
        SPX r9,  r11                    /* (2,4) */
        SPX r10, rax                    /* (3,5) */
        SPX r8,  r9                     /* (1,2) */
        SPX r10, r11                    /* (3,4) */
        SPX rax, rcx                    /* (5,6) */

        mov     %rdi, (%rbx)
        mov     %r8,  8(%rbx)
        mov     %r9,  16(%rbx)
        mov     %r10, 24(%rbx)
        mov     %r11, 32(%rbx)
        mov     %rax, 40(%rbx)
        mov     %rcx, 48(%rbx)
        mov     %rdx, 56(%rbx)

        add     $64, %rbx
        dec     %rbp
        jnz     .Lsloop
.Lspop:
        pop     %rbp
        pop     %rbx
        ret

        .size   sort8, . - sort8
        .section .note.GNU-stack,"",@progbits
