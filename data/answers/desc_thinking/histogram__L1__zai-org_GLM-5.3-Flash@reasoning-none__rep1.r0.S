/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 (Linux), GNU assembler, AT&T syntax.
 *   rdi = n,  rsi = data,  rdx = nbins,  rcx = hist
 *
 * Phase 1: zero hist[0..nbins-1] using AVX2 32-byte stores for full
 *          4-long blocks, scalar stores for the remainder.
 * Phase 2: for i in [0,n): hist[data[i]] += 1, unrolled 4 elements per
 *          iteration (increments are plain non-atomic read-modify-writes;
 *          duplicate bins inside a group stay correct because same-address
 *          same-thread program order is honored by the architecture).
 *
 * Clobbers: caller-saved registers only (rax, rcx, rdx, rsi, rdi, r8-r11).
 * Requires AVX/AVX2. No external calls.
 */

    .text
    .p2align 4
    .globl histogram
    .type  histogram, @function
histogram:
    /* ---------------- zero hist[0..nbins-1] ---------------- */
    vpxor   %ymm0, %ymm0, %ymm0        /* zero vector                 */
    mov     %rdx, %r11
    shr     $2, %r11                   /* number of full 32-byte blocks */
    mov     %rdx, %r8
    and     $3, %r8                    /* leftover longs: 0..3         */
    mov     %rcx, %r9                  /* store cursor = hist          */

    test    %r11, %r11
    je      .Lzero_tail
.Lzero_blocks:
    vmovdqu %ymm0, (%r9)
    add     $32, %r9
    dec     %r11
    jne     .Lzero_blocks

.Lzero_tail:
    test    %r8, %r8
    je      .Lzero_done
.Lzero_longs:
    movq    $0, (%r9)
    add     $8, %r9
    dec     %r8
    jne     .Lzero_longs
.Lzero_done:

    /* ---------------- counting phase ---------------- */
    /* rdi = n, rsi = data, rcx = hist (all preserved) */
    mov     %rdi, %rdx
    and     $-4, %rdx                  /* elements processed by groups of 4 */
    xor     %r8, %r8                   /* i = 0                             */

    .p2align 4
.Lgroup:
    cmp     %rdx, %r8
    jae     .Ltail
    mov     (%rsi,%r8,8), %rax         /* v0 = data[i+0] */
    mov     8(%rsi,%r8,8), %r9         /* v1 = data[i+1] */
    mov     16(%rsi,%r8,8), %r10       /* v2 = data[i+2] */
    mov     24(%rsi,%r8,8), %r11       /* v3 = data[i+3] */
    incq    (%rcx,%rax,8)              /* hist[v0]++ */
    incq    (%rcx,%r9,8)               /* hist[v1]++ */
    incq    (%rcx,%r10,8)              /* hist[v2]++ */
    incq    (%rcx,%r11,8)              /* hist[v3]++ */
    add     $4, %r8
    jmp     .Lgroup

    .p2align 4
.Ltail:
    cmp     %rdi, %r8
    jae     .Ldone
    mov     (%rsi,%r8,8), %rax
    incq    (%rcx,%rax,8)
    add     $1, %r8
    jmp     .Ltail

.Ldone:
    vzeroupper
    ret

    .size   histogram, .-histogram
