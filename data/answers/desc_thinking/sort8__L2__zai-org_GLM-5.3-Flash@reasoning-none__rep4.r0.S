/* sort8 — ascending in-place sort of every group of 8 consecutive longs.
 *
 * void sort8(long n, long *a)
 *   System V x86-64: rdi = n (positive multiple of 8), rsi = a.
 *
 * Strategy: process 4 groups at a time. Load them, transpose so that each
 * ymm register holds one element index (column) across the 4 groups, apply
 * the 19-comparator Batcher odd-even mergesort network lane-wise, transpose
 * back, store. Leftover groups (n mod 32 != 0) are handled by re-sorting the
 * last full block of 4 groups, which covers exactly the leftover groups
 * (sorting already-sorted groups is idempotent). Very small inputs (fewer
 * than 4 groups) go through a plain scalar path using the same network.
 * No AVX-512, no calls, only volatile registers (plus saved rbp/rbx).
 */

    .text
    .globl  sort8
    .type   sort8, @function

/* VPX p, q : vector compare-exchange of columns p and q.
 * Per 64-bit lane: min -> %ymm\p, max -> %ymm\q.
 * %ymm12 = compare mask, %ymm13 = temp. */
.macro  VPX p, q
    vpcmpgtq    %ymm\q, %ymm\p, %ymm12
    vblendvpd   %ymm12, %ymm\p, %ymm\q, %ymm13
    vblendvpd   %ymm12, %ymm\q, %ymm\p, %ymm\q
    vmovdqa     %ymm13, %ymm\p
.endm

/* SPX a, b : scalar compare-exchange of two GPRs. min -> a, max -> b. */
.macro  SPX a, b
    mov     %\a, %rsi
    cmp     %\b, %rsi
    cmovg   %\b, %\a
    cmovg   %rsi, %\b
.endm

/* VLOADTRANS: load 4 groups (256 bytes at (%rsi)) and transpose to columns.
 * Bytes 64*g + 32*{0,1} are groups g'e low/high halves. After this macro
 * %ymm_i holds element i of groups 0..3 (and %ymm8..13 are scratch). */
.macro  VLOADTRANS
    vmovdqu     (%rsi),      %ymm0
    vmovdqu     32(%rsi),    %ymm1
    vmovdqu     64(%rsi),    %ymm2
    vmovdqu     96(%rsi),    %ymm3
    vmovdqu     128(%rsi),   %ymm4
    vmovdqu     160(%rsi),   %ymm5
    vmovdqu     192(%rsi),   %ymm6
    vmovdqu     224(%rsi),   %ymm7
    /* gather lane pairs across groups (g0,g2) and (g1,g3) */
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

/* VSTORETRANS: transpose columns back to row layout and store at (%rsi). */
.macro  VSTORETRANS
    vpunpcklqdq %ymm1, %ymm0, %ymm8
    vpunpckhqdq %ymm1, %ymm0, %ymm9
    vpunpcklqdq %ymm3, %ymm2, %ymm10
    vpunpckhqdq %ymm3, %ymm2, %ymm11
    vperm2i128  $0x20, %ymm10, %ymm8,  %ymm0     /* g0 e0-3 */
    vperm2i128  $0x31, %ymm10, %ymm8,  %ymm1     /* g2 e0-3 */
    vperm2i128  $0x20, %ymm11, %ymm9,  %ymm2     /* g1 e0-3 */
    vperm2i128  $0x31, %ymm11, %ymm9,  %ymm3     /* g3 e0-3 */
    vpunpcklqdq %ymm5, %ymm4, %ymm8
    vpunpckhqdq %ymm5, %ymm4, %ymm9
    vpunpcklqdq %ymm7, %ymm6, %ymm10
    vpunpckhqdq %ymm7, %ymm6, %ymm11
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

/* The 19-comparator network (Batcher odd-even mergesort, n = 8): */
/* (0,1)(2,3)(4,5)(6,7) | (0,2)(1,3)(4,6)(5,7) | (1,2)(5,6)      */
/* (0,4)(1,5)(2,6)(3,7) | (2,4)(3,5) | (1,2)(3,4)(5,6)          */

sort8:
    mov     %rdi, %r8
    shr     $3, %r8                 /* r8 = number of 8-element groups */
    mov     %r8, %r9
    shr     $2, %r9                 /* r9 = number of full 4-group blocks */
    and     $3, %r8                 /* r8 = leftover groups (0..3) */

    test    %r9, %r9
    jz      .Lscalar

    shl     $8, %r9                 /* bytes covered by the full blocks */
    lea     (%rsi, %r9), %rdi       /* rdi = end of full-block area */

.Lvloop:
    cmp     %rdi, %rsi
    jae     .Lvtail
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

    /* 1..3 groups left over: re-sort the last full block of 4 groups,
       which covers exactly the leftover (and already-sorted) groups. */
.Lvtail:
    test    %r8, %r8
    jz      .Ldone
    sub     $256, %rsi
    shl     $6, %r8
    add     %r8, %rsi               /* point at group gcount-4 */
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

.Ldone:
    vzeroupper
    ret

.Lscalar:                           /* fewer than 4 groups in total */
    push    %rbx
    push    %rbp
    mov     %r8, %rbp               /* 1..3 groups */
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
