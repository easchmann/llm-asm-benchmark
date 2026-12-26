/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * GNU as, AT&T syntax, x86-64 System V, AVX2 (no AVX-512), no calls.
 *
 * Strategy:
 *   Phase A: zero hist (vector 4-at-a-time + scalar remainder).
 *   Phase B: process data in chunks of 4. One vpgatherqq fetches the 4
 *            current counts; rank-corrected increments repair duplicates
 *            within the chunk (inc_j = 1 + |{i<j : d_i == d_j}|); stores
 *            are issued in strictly increasing lane order so the last
 *            lane sharing a bin writes the full chunk total.
 *   Phase C: scalar tail for n & 3 leftover elements (plain RMW).
 *
 * NOTE on gather syntax (fixed): AT&T reverses the whole Intel operand
 * list.  Intel "vpgatherqq ymm_dst, m256, ymm_mask" becomes
 * "vpgatherqq %ymm_mask, (base,%ymm_idx,scale), %ymm_dst" in AT&T
 * syntax, i.e. the all-ones MASK register comes FIRST and the
 * DESTINATION comes LAST.  Writing memory first / dest middle / mask
 * last is rejected by the assembler (operand size mismatch).
 */
    .text
    .globl histogram
    .type histogram, @function
histogram:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* Register roles (SysV entry: rdi=n, rsi=data, rdx=nbins, rcx=hist) */
    mov  %rcx, %rbx                 /* rbx = hist base */
    mov  %rsi, %r12                 /* r12 = data pointer */
    mov  %rdi, %r13
    and  $-4, %r13                  /* r13 = n & ~3  (full chunks) */
    mov  %rdi, %r15
    and  $3, %r15                   /* r15 = n & 3   (tail elements) */

/* ---------------- Phase A: zero hist[0 .. nbins) ---------------- */
    vpxor %ymm3, %ymm3, %ymm3
.Lzero_vec:
    cmp  $4, %rdx
    jb   .Lzero_tail
    vmovdqu %ymm3, -32(%rbx,%rdx,8)
    sub  $4, %rdx
    jmp  .Lzero_vec
.Lzero_tail:
    test %rdx, %rdx
    je   .Lzero_done
.Lzero_loop:
    movq $0, -8(%rbx,%rdx,8)
    dec  %rdx
    jnz  .Lzero_loop
.Lzero_done:

/* ---------------- Phase B: main loop, chunks of 4 ---------------- */
    test %r13, %r13
    je   .Lphase_c
    vpcmpeqd %ymm0, %ymm0, %ymm0    /* all-ones gather mask (read-only) */
.Lchunk:
    /* load 4 bins */
    vmovdqu (%r12), %ymm1
    /* gather current counts hist[d_j] (full 64-bit VSIB indices).
       AT&T order: mask ymm0 FIRST, VSIB memory source, dest ymm2 LAST. */
    vpgatherqq %ymm0, (%rbx,%ymm1,8), %ymm2
    /* extract bins */
    vmovq   %xmm1, %r8              /* d0 */
    vpextrq $1, %xmm1, %r9          /* d1 */
    vextracti128 $1, %ymm1, %xmm3
    vmovq   %xmm3, %r10             /* d2 */
    vpextrq $1, %xmm3, %r11         /* d3 */
    /* extract gathered counts */
    vmovq   %xmm2, %rax             /* g0 */
    vpextrq $1, %xmm2, %rcx         /* g1 */
    vextracti128 $1, %ymm2, %xmm4
    vmovq   %xmm4, %rdx             /* g2 */
    vpextrq $1, %xmm4, %r14         /* g3 */

    /* c0 = g0 + 1 ; early store (any later same-bin store supersedes it) */
    inc  %rax
    mov  %rax, (%rbx,%r8,8)

    /* c1 = g1 + 1 + (d1==d0) */
    cmp  %r8, %r9
    sete %sil
    movzx %sil, %rsi
    inc  %rcx
    add  %rsi, %rcx
    mov  %rcx, (%rbx,%r9,8)

    /* c2 = g2 + 1 + (d2==d0) + (d2==d1) */
    cmp  %r8, %r10
    sete %dil
    movzx %dil, %rdi
    cmp  %r9, %r10
    sete %sil
    movzx %sil, %rsi
    inc  %rdx
    add  %rdi, %rdx
    add  %rsi, %rdx
    mov  %rdx, (%rbx,%r10,8)

    /* c3 = g3 + 1 + (d3==d0) + (d3==d1) + (d3==d2) */
    cmp  %r8, %r11
    sete %sil
    movzx %sil, %rsi
    cmp  %r9, %r11
    sete %dil
    movzx %dil, %rdi
    cmp  %r10, %r11
    sete %al
    movzx %al, %rax
    inc  %r14
    add  %rsi, %r14
    add  %rdi, %r14
    add  %rax, %r14
    mov  %r14, (%rbx,%r11,8)

    add  $32, %r12
    sub  $4, %r13
    jnz  .Lchunk

/* ---------------- Phase C: scalar tail (n & 3 elements) ---------------- */
.Lphase_c:
    test %r15, %r15
    je   .Ldone
.Ltail_loop:
    mov  (%r12), %rax
    incq (%rbx,%rax,8)
    add  $8, %r12
    dec  %r15
    jnz  .Ltail_loop
.Ldone:
    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
    .size histogram, .-histogram
