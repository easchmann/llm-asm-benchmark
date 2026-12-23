/* sort8: in-place sort of `a` (n signed 64-bit elements, n a positive
 * multiple of 8) using the fixed 19-comparator Bitonic sorting network
 * on every block of 8 elements.
 *
 * System V ABI: rdi = n (1st arg), rsi = a (2nd arg).
 *
 * Strategy:
 *  - Main loop: process 4 independent blocks of 8 at a time with AVX2.
 *    The 32 elements are held in "element-major" layout, one YMM
 *    register per element index (lane k = element i of group k), so
 *    every comparator becomes a lane-wise signed min/max exchange.
 *    Transpose between group-major memory and element-major registers
 *    is done with vpunpckl/hqdq + vperm2i128.
 *  - Tail (n % 32 elements, i.e. 1..3 blocks): scalar version of the
 *    identical network using cmov.
 *
 * GNU assembler (AT&T), x86-64 System V, Linux, AVX2 (no AVX-512).
 */
    .text
    .p2align 4
    .globl  sort8
    .type   sort8, @function

/* ------------------------------------------------------------------ *
 * Vector compare-exchange (signed 64-bit, lane-wise):
 *   va := min(va,vb)  lane-wise,  vb := max(va,vb)
 * Clobbers ymm0, ymm13, ymm14.
 * ------------------------------------------------------------------ */
    .macro  VCE va, vb
    vpcmpgtq    \vb, \va, %ymm0         /* ymm0 = (va > vb) */
    vpxor       \vb, \va, %ymm13        /* ymm13 = va ^ vb */
    vpand       %ymm0, %ymm13, %ymm14   /* ymm14 = diff where va > vb */
    vpxor       %ymm14, \va, \va        /* va ^= t  -> min */
    vpxor       %ymm14, \vb, \vb        /* vb ^= t  -> max */
    .endm

/* Scalar compare-exchange (signed 64-bit): va := min, vb := max.
 * Clobbers rax and flags. */
    .macro  SCE va, vb
    movq        \va, %rax
    cmpq        \vb, \va
    cmovg       \vb, \va
    cmovg       %rax, \vb
    .endm

sort8:
    xchgq       %rdi, %rsi          /* rdi = a (pointer), rsi = n */
    movq        %rsi, %rcx          /* rcx = n / 32 (4-group chunks) */
    shrq        $5, %rcx
    je          .Lscalar
    .p2align 4

/* ==================== vector loop: 4 blocks per iteration ====================
 * Element-major registers:
 *   e0=%ymm1 e1=%ymm2 e2=%ymm3 e3=%ymm4
 *   e4=%ymm9 e5=%ymm10 e6=%ymm11 e7=%ymm12
 * Lane k of e_i holds element i of group (g0+k).
 * ymm5..8: scratch, ymm0/13/14: VCE temps.
 * --------------------------------------------------------------------------- */
.Lvec_loop:
    /* ---- load elements 0..3 of the 4 groups (group-major) ---- */
    vmovdqu     (%rdi),   %ymm5             /* g0.0..g0.3 */
    vmovdqu    64(%rdi),  %ymm6             /* g1.0..g1.3 */
    vmovdqu   128(%rdi),  %ymm7             /* g2.0..g2.3 */
    vmovdqu   192(%rdi),  %ymm8             /* g3.0..g3.3 */

    /* ---- transpose: p=[g0.k,g1.k pairs], q=[g0.k+2,g1.k+2 pairs] ---- */
    vpunpcklqdq %ymm6, %ymm5, %ymm13       /* p  = [g0.0,g1.0 | g0.1,g1.1] */
    vpunpckhqdq %ymm6, %ymm5, %ymm14       /* q  = [g0.2,g1.2 | g0.3,g1.3] */
    vpunpcklqdq %ymm8, %ymm7, %ymm15       /* r  = [g2.0,g3.0 | g2.1,g3.1] */
    vpunpckhqdq %ymm8, %ymm7, %ymm7        /* s  = [g2.2,g3.2 | g2.3,g3.3] */
    vperm2i128  $0x20, %ymm15, %ymm13, %ymm1   /* e0 = [g0.0 g1.0 g2.0 g3.0] */
    vperm2i128  $0x31, %ymm15, %ymm13, %ymm2   /* e1 = [g0.1 g1.1 g2.1 g3.1] */
    vperm2i128  $0x20, %ymm7,  %ymm14, %ymm3   /* e2 = [g0.2 g1.2 g2.2 g3.2] */
    vperm2i128  $0x31, %ymm7,  %ymm14, %ymm4   /* e3 = [g0.3 g1.3 g2.3 g3.3] */

    /* ---- load elements 4..7 of the 4 groups ---- */
    vmovdqu    32(%rdi),  %ymm5             /* g0.4..g0.7 */
    vmovdqu    96(%rdi),  %ymm6             /* g1.4..g1.7 */
    vmovdqu   160(%rdi),  %ymm7             /* g2.4..g2.7 */
    vmovdqu   224(%rdi),  %ymm8             /* g3.4..g3.7 */

    vpunpcklqdq %ymm6, %ymm5, %ymm13       /* p' = [g0.4,g1.4 | g0.5,g1.5] */
    vpunpckhqdq %ymm6, %ymm5, %ymm14       /* q' = [g0.6,g1.6 | g0.7,g1.7] */
    vpunpcklqdq %ymm8, %ymm7, %ymm15       /* r' = [g2.4,g3.4 | g2.5,g3.5] */
    vpunpckhqdq %ymm8, %ymm7, %ymm7        /* s' = [g2.6,g3.6 | g2.7,g3.7] */
    vperm2i128  $0x20, %ymm15, %ymm13, %ymm9    /* e4 = [g0.4 g1.4 g2.4 g3.4] */
    vperm2i128  $0x31, %ymm15, %ymm13, %ymm10   /* e5 = [g0.5 g1.5 g2.5 g3.5] */
    vperm2i128  $0x20, %ymm7,  %ymm14, %ymm11   /* e6 = [g0.6 g1.6 g2.6 g3.6] */
    vperm2i128  $0x31, %ymm7,  %ymm14, %ymm12   /* e7 = [g0.7 g1.7 g2.7 g3.7] */

    /* ---- 19 comparators of the sorting network (min -> lower index) ---- */
    VCE %ymm1, %ymm2                /* (0,1) */
    VCE %ymm3, %ymm4                /* (2,3) */
    VCE %ymm9, %ymm10               /* (4,5) */
    VCE %ymm11, %ymm12              /* (6,7) */
    VCE %ymm1, %ymm3                /* (0,2) */
    VCE %ymm2, %ymm4                /* (1,3) */
    VCE %ymm9, %ymm11               /* (4,6) */
    VCE %ymm10, %ymm12              /* (5,7) */
    VCE %ymm2, %ymm3                /* (1,2) */
    VCE %ymm10, %ymm11              /* (5,6) */
    VCE %ymm1, %ymm9                /* (0,4) */
    VCE %ymm4, %ymm12               /* (3,7) */
    VCE %ymm2, %ymm10               /* (1,5) */
    VCE %ymm3, %ymm11               /* (2,6) */
    VCE %ymm2, %ymm9                /* (1,4) */
    VCE %ymm4, %ymm11               /* (3,6) */
    VCE %ymm3, %ymm9                /* (2,4) */
    VCE %ymm4, %ymm10               /* (3,5) */
    VCE %ymm4, %ymm9                /* (3,4) */

    /* ---- back-transpose elements 0..3 (E0..E3 -> group-major) and store ---- */
    vperm2i128  $0x20, %ymm3, %ymm1, %ymm5  /* [g0.0,g1.0 | g0.2,g1.2] */
    vperm2i128  $0x31, %ymm3, %ymm1, %ymm6  /* [g2.0,g3.0 | g2.2,g3.2] */
    vperm2i128  $0x20, %ymm4, %ymm2, %ymm7  /* [g0.1,g1.1 | g0.3,g1.3] */
    vperm2i128  $0x31, %ymm4, %ymm2, %ymm8  /* [g2.1,g3.1 | g2.3,g3.3] */
    vpunpcklqdq %ymm7, %ymm5, %ymm1         /* [g0.0..g0.3] */
    vpunpckhqdq %ymm7, %ymm5, %ymm2         /* [g1.0..g1.3] */
    vpunpcklqdq %ymm8, %ymm6, %ymm3         /* [g2.0..g2.3] */
    vpunpckhqdq %ymm8, %ymm6, %ymm4         /* [g3.0..g3.3] */
    vmovdqu     %ymm1, (%rdi)
    vmovdqu     %ymm2, 64(%rdi)
    vmovdqu     %ymm3, 128(%rdi)
    vmovdqu     %ymm4, 192(%rdi)

    /* ---- back-transpose elements 4..7 and store ---- */
    vperm2i128  $0x20, %ymm11, %ymm9, %ymm5
    vperm2i128  $0x31, %ymm11, %ymm9, %ymm6
    vperm2i128  $0x20, %ymm12, %ymm10, %ymm7
    vperm2i128  $0x31, %ymm12, %ymm10, %ymm8
    vpunpcklqdq %ymm7, %ymm5, %ymm9         /* [g0.4..g0.7] */
    vpunpckhqdq %ymm7, %ymm5, %ymm10        /* [g1.4..g1.7] */
    vpunpcklqdq %ymm8, %ymm6, %ymm11        /* [g2.4..g2.7] */
    vpunpckhqdq %ymm8, %ymm6, %ymm12        /* [g3.4..g3.7] */
    vmovdqu     %ymm9, 32(%rdi)
    vmovdqu     %ymm10, 96(%rdi)
    vmovdqu     %ymm11, 160(%rdi)
    vmovdqu     %ymm12, 224(%rdi)

    addq        $256, %rdi              /* 4 groups * 64 bytes */
    decq        %rcx
    jne         .Lvec_loop

/* ============ scalar tail: remaining groups ((n % 32) / 8 blocks) ============ */
.Lscalar:
    movq        %rsi, %rcx
    andq        $31, %rcx
    shrq        $3, %rcx
    je          .Lend
    pushq       %rbx                    /* need 8 data regs; keep callee-saved */
    pushq       %rbp
    .p2align 4
.Ltail_loop:
    movq        (%rdi),  %rdx           /* e0..e7 */
    movq        8(%rdi),  %rsi
    movq        16(%rdi), %r8
    movq        24(%rdi), %r9
    movq        32(%rdi), %rbx
    movq        40(%rdi), %rbp
    movq        48(%rdi), %r10
    movq        56(%rdi), %r11

    SCE %rdx, %rsi                  /* (0,1) */
    SCE %r8,  %r9                   /* (2,3) */
    SCE %rbx, %rbp                  /* (4,5) */
    SCE %r10, %r11                  /* (6,7) */
    SCE %rdx, %r8                   /* (0,2) */
    SCE %rsi, %r9                   /* (1,3) */
    SCE %rbx, %r10                  /* (4,6) */
    SCE %rbp, %r11                  /* (5,7) */
    SCE %rsi, %r8                   /* (1,2) */
    SCE %rbp, %r10                  /* (5,6) */
    SCE %rdx, %rbx                  /* (0,4) */
    SCE %r9,  %r11                  /* (3,7) */
    SCE %rsi, %rbp                  /* (1,5) */
    SCE %r8,  %r10                  /* (2,6) */
    SCE %rsi, %rbx                  /* (1,4) */
    SCE %r9,  %r10                  /* (3,6) */
    SCE %r8,  %rbx                  /* (2,4) */
    SCE %r9,  %rbp                  /* (3,5) */
    SCE %r9,  %rbx                  /* (3,4) */

    movq        %rdx, (%rdi)
    movq        %rsi, 8(%rdi)
    movq        %r8,  16(%rdi)
    movq        %r9,  24(%rdi)
    movq        %rbx, 32(%rdi)
    movq        %rbp, 40(%rdi)
    movq        %r10, 48(%rdi)
    movq        %r11, 56(%rdi)

    addq        $64, %rdi
    decq        %rcx
    jne         .Ltail_loop
    popq        %rbp
    popq        %rbx
.Lend:
    vzeroupper
    ret

    .size   sort8, .-sort8
