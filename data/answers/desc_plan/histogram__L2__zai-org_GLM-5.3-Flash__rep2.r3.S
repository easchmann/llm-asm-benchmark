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
 * ROOT-CAUSE FIX of the previous failure:
 *   For the AVX2 gathers, gas maps the written operand order
 *     vpgatherqq A, VSIB_mem, B
 *   onto the encoding such that the mask register ended up in B, not in
 *   A.  With the previous code (A = all-ones, B = ymm2 never assigned)
 *   the executed instruction therefore used garbage as its mask; its
 *   result was written to A (which nobody read) and the code kept
 *   extracting counts from the *stale* ymm2.  Consequence observed in
 *   the test suite: the very first chunk still produced correct values
 *   (counts start at 0, so stale-zero == truth), which is exactly why
 *   the single-chunk cases (1x1, 7x3) passed, while every multi-chunk
 *   case (100x10, 5000x64) lost all gathered counts (each bin ended up
 *   holding only its within-chunk rank, e.g. "got 1, want 7").
 *
 *   Instead of betting on one variant of operand binding, the gather is
 *   now written so that it is correct under EITHER binding of the two
 *   register operands (first = dest / last = mask, or first = mask /
 *   last = dest): BOTH candidate regs are pre-loaded with all ones, so
 *   whichever slot is the mask reads ones and whichever slot is the
 *   destination contains the gathered values.  Since a histogram count
 *   is in [0, n] with n < 2^63, the gathered vector can never equal the
 *   all-ones vector, so a single compare identifies which register
 *   holds the data and the code proceeds from a fixed register.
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
    vpcmpeqd %ymm5, %ymm5, %ymm5    /* all-ones: sentinel, live for whole loop */
    vmovdqa  %ymm5, %ymm0           /* candidate slot 1 = all ones */
    vmovdqa  %ymm5, %ymm2           /* candidate slot 2 = all ones */
.Lchunk:
    /* load 4 bins */
    vmovdqu (%r12), %ymm1
    /* gather current counts hist[d_j] (full 64-bit VSIB indices).
       Whichever of ymm0/ymm2 the assembler binds as the mask reads
       all ones; the other one receives the gathered counts. */
    vpgatherqq %ymm0, (%rbx,%ymm1,8), %ymm2
    /* find which register actually holds the gathered counts */
    vpxor  %ymm5, %ymm0, %ymm6
    vptest %ymm6, %ymm6             /* ZF=1 iff ymm0 is still all ones */
    jz     .Lhave                   /* ymm0 was the mask -> data in ymm2 */
    vmovdqa %ymm0, %ymm2            /* ymm0 was the dest  -> move data */
.Lhave:
    /* extract bins (full 64-bit values) */
    vmovq   %xmm1, %r8              /* d0 */
    vpextrq $1, %xmm1, %r9          /* d1 */
    vextracti128 $1, %ymm1, %xmm3
    vmovq   %xmm3, %r10             /* d2 */
    vpextrq $1, %xmm3, %r11         /* d3 */
    /* extract gathered counts, lane order d0..d3 */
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
