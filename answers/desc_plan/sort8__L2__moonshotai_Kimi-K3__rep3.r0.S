/* ------------------------------------------------------------------ *
 *  void sort8(long n, long *a)                                        *
 *                                                                     *
 *  rdi = n   (positive multiple of 8, element count)                  *
 *  rsi = a   (array of signed 64-bit ints, sorted in place)           *
 *                                                                     *
 *  For each g in [0, n/8): sort (a[8g], ..., a[8g+7]) ascending.      *
 *                                                                     *
 *  Main loop: 4 blocks/iteration via AVX2.  An 8x4 qword transpose    *
 *  puts element j of all 4 groups into one ymm register, so the       *
 *  19-comparator Batcher network runs with purely vertical ops        *
 *  (vpcmpgtq + 2x vpblendvb + vmovdqa per comparator).                *
 *  Tail loop: remaining 0-3 blocks, scalar branchless cmov network.   *
 *  AVX2 only; no calls; only rbx/rbp (callee-saved) are preserved.    *
 * ------------------------------------------------------------------ */

    .text
    .p2align 4
    .globl sort8
    .type  sort8, @function

/* vertical compare-exchange: ri <- min(ri,rj), rj <- max(ri,rj) (signed qwords) */
.macro VCE ri, rj
    vpcmpgtq \rj, \ri, %ymm8          /* mask = all-ones qwords where ri > rj */
    vpblendvb %ymm8, \rj, \ri, %ymm9  /* ymm9 = min                           */
    vpblendvb %ymm8, \ri, \rj, \rj    /* rj   = max                           */
    vmovdqa   %ymm9, \ri              /* ri   = min                           */
.endm

/* scalar compare-exchange: ri <- min(ri,rj), rj <- max(ri,rj) (signed) */
.macro SCE ri, rj
    movq  \ri, %rdi
    cmpq  \rj, \ri
    cmovg \rj, \ri
    cmovg %rdi, \rj
.endm

sort8:
    pushq %rbx                        /* rbx, rbp: tail elements e6, e7       */
    pushq %rbp
    movq  %rdi, %rcx
    andq  $-32, %rcx                  /* rcx = n rounded down to mult of 32   */
    leaq  (%rsi,%rcx,8), %rdx         /* rdx = end of vectorized region       */
    leaq  (%rsi,%rdi,8), %r8          /* r8  = end of array                   */

    cmpq  %rdx, %rsi
    jae   .Ltail_check

    .p2align 4
.Lvec_loop:                           /* 4 blocks = 32 elements = 256 bytes   */
    /* ---- load rows: L_{2g}=elems 0..3 of group g, L_{2g+1}=elems 4..7 ---- */
    vmovdqu   0(%rsi), %ymm0
    vmovdqu  32(%rsi), %ymm1
    vmovdqu  64(%rsi), %ymm2
    vmovdqu  96(%rsi), %ymm3
    vmovdqu 128(%rsi), %ymm4
    vmovdqu 160(%rsi), %ymm5
    vmovdqu 192(%rsi), %ymm6
    vmovdqu 224(%rsi), %ymm7

    /* ---- transpose low halves: rows (L0,L2,L4,L6) -> E0..E3 ---- */
    vpunpcklqdq %ymm2,  %ymm0,  %ymm8
    vpunpckhqdq %ymm2,  %ymm0,  %ymm9
    vpunpcklqdq %ymm6,  %ymm4,  %ymm10
    vpunpckhqdq %ymm6,  %ymm4,  %ymm11
    vperm2i128  $0x20,  %ymm10, %ymm8,  %ymm12  /* E0 = elem 0 of groups 0..3 */
    vperm2i128  $0x20,  %ymm11, %ymm9,  %ymm13  /* E1 */
    vperm2i128  $0x31,  %ymm10, %ymm8,  %ymm14  /* E2 */
    vperm2i128  $0x31,  %ymm11, %ymm9,  %ymm15  /* E3 */

    /* ---- transpose high halves: rows (L1,L3,L5,L7) -> E4..E7 ---- */
    vpunpcklqdq %ymm3,  %ymm1,  %ymm8
    vpunpckhqdq %ymm3,  %ymm1,  %ymm9
    vpunpcklqdq %ymm7,  %ymm5,  %ymm10
    vpunpckhqdq %ymm7,  %ymm5,  %ymm11
    vperm2i128  $0x20,  %ymm10, %ymm8,  %ymm4   /* E4 */
    vperm2i128  $0x20,  %ymm11, %ymm9,  %ymm5   /* E5 */
    vperm2i128  $0x31,  %ymm10, %ymm8,  %ymm6   /* E6 */
    vperm2i128  $0x31,  %ymm11, %ymm9,  %ymm7   /* E7 */

    /* ---- 19-comparator sorting network (Batcher), 8 independent lanes ---- */
    VCE %ymm12, %ymm13            /* (0,1) */
    VCE %ymm14, %ymm15            /* (2,3) */
    VCE %ymm4,  %ymm5             /* (4,5) */
    VCE %ymm6,  %ymm7             /* (6,7) */
    VCE %ymm12, %ymm14            /* (0,2) */
    VCE %ymm13, %ymm15            /* (1,3) */
    VCE %ymm4,  %ymm6             /* (4,6) */
    VCE %ymm5,  %ymm7             /* (5,7) */
    VCE %ymm13, %ymm14            /* (1,2) */
    VCE %ymm5,  %ymm6             /* (5,6) */
    VCE %ymm12, %ymm4             /* (0,4) */
    VCE %ymm13, %ymm5             /* (1,5) */
    VCE %ymm14, %ymm6             /* (2,6) */
    VCE %ymm15, %ymm7             /* (3,7) */
    VCE %ymm14, %ymm4             /* (2,4) */
    VCE %ymm15, %ymm5             /* (3,5) */
    VCE %ymm13, %ymm14            /* (1,2) */
    VCE %ymm15, %ymm4             /* (3,4) */
    VCE %ymm5,  %ymm6             /* (5,6) */

    /* ---- transpose back: E0..E3 -> low halves of groups 0..3 ---- */
    vpunpcklqdq %ymm13, %ymm12, %ymm8
    vpunpckhqdq %ymm13, %ymm12, %ymm9
    vpunpcklqdq %ymm15, %ymm14, %ymm10
    vpunpckhqdq %ymm15, %ymm14, %ymm11
    vperm2i128  $0x20,  %ymm10, %ymm8,  %ymm0   /* group0 e0..e3 */
    vperm2i128  $0x20,  %ymm11, %ymm9,  %ymm1   /* group1 e0..e3 */
    vperm2i128  $0x31,  %ymm10, %ymm8,  %ymm2   /* group2 e0..e3 */
    vperm2i128  $0x31,  %ymm11, %ymm9,  %ymm3   /* group3 e0..e3 */

    /* ---- transpose back: E4..E7 -> high halves of groups 0..3 ---- */
    vpunpcklqdq %ymm5,  %ymm4,  %ymm8
    vpunpckhqdq %ymm5,  %ymm4,  %ymm9
    vpunpcklqdq %ymm7,  %ymm6,  %ymm10
    vpunpckhqdq %ymm7,  %ymm6,  %ymm11
    vperm2i128  $0x20,  %ymm10, %ymm8,  %ymm4   /* group0 e4..e7 */
    vperm2i128  $0x20,  %ymm11, %ymm9,  %ymm5   /* group1 e4..e7 */
    vperm2i128  $0x31,  %ymm10, %ymm8,  %ymm6   /* group2 e4..e7 */
    vperm2i128  $0x31,  %ymm11, %ymm9,  %ymm7   /* group3 e4..e7 */

    vmovdqu %ymm0,   0(%rsi)
    vmovdqu %ymm4,  32(%rsi)
    vmovdqu %ymm1,  64(%rsi)
    vmovdqu %ymm5,  96(%rsi)
    vmovdqu %ymm2, 128(%rsi)
    vmovdqu %ymm6, 160(%rsi)
    vmovdqu %ymm3, 192(%rsi)
    vmovdqu %ymm7, 224(%rsi)

    addq  $256, %rsi
    cmpq  %rdx, %rsi
    jb    .Lvec_loop

.Ltail_check:
    cmpq  %r8, %rsi
    jae   .Ldone

    .p2align 4
.Lscalar_loop:                        /* one block (8 elements) per iteration */
    movq  0(%rsi), %rax               /* e0 */
    movq  8(%rsi), %rcx               /* e1 */
    movq 16(%rsi), %rdx               /* e2 */
    movq 24(%rsi), %r9                /* e3 */
    movq 32(%rsi), %r10               /* e4 */
    movq 40(%rsi), %r11               /* e5 */
    movq 48(%rsi), %rbx               /* e6 */
    movq 56(%rsi), %rbp               /* e7 */

    SCE %rax, %rcx                    /* (0,1) */
    SCE %rdx, %r9                     /* (2,3) */
    SCE %r10, %r11                    /* (4,5) */
    SCE %rbx, %rbp                    /* (6,7) */
    SCE %rax, %rdx                    /* (0,2) */
    SCE %rcx, %r9                     /* (1,3) */
    SCE %r10, %rbx                    /* (4,6) */
    SCE %r11, %rbp                    /* (5,7) */
    SCE %rcx, %rdx                    /* (1,2) */
    SCE %r11, %rbx                    /* (5,6) */
    SCE %rax, %r10                    /* (0,4) */
    SCE %rcx, %r11                    /* (1,5) */
    SCE %rdx, %rbx                    /* (2,6) */
    SCE %r9,  %rbp                    /* (3,7) */
    SCE %rdx, %r10                    /* (2,4) */
    SCE %r9,  %r11                    /* (3,5) */
    SCE %rcx, %rdx                    /* (1,2) */
    SCE %r9,  %r10                    /* (3,4) */
    SCE %r11, %rbx                    /* (5,6) */

    movq %rax,  0(%rsi)
    movq %rcx,  8(%rsi)
    movq %rdx, 16(%rsi)
    movq %r9,  24(%rsi)
    movq %r10, 32(%rsi)
    movq %r11, 40(%rsi)
    movq %rbx, 48(%rsi)
    movq %rbp, 56(%rsi)

    addq $64, %rsi
    cmpq %r8, %rsi
    jb   .Lscalar_loop

.Ldone:
    vzeroupper
    popq %rbp
    popq %rbx
    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
