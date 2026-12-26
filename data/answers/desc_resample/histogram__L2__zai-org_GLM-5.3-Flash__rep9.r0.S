    .text
    .globl histogram
    .type  histogram, @function

/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 register arguments:
 *   rdi = n          (number of elements in data)
 *   rsi = data       (pointer to input values, each in [0, nbins-1])
 *   rdx = nbins      (number of histogram bins)
 *   rcx = hist       (pointer to output histogram, initially undefined)
 *
 * Clobbers: rax, rcx, rdx, rsi, r8, r9, r10, r11
 */
histogram:
    /* ---------- Phase 1: zero the histogram ---------- */

    /* rdx = nbins, rcx = hist (running pointer), total bytes = nbins*8 */
    mov    %rdx, %r8              /* r8 = remaining bytes to zero */
    vxorps %ymm0, %ymm0, %ymm0   /* all-zero vector */

zerovec:
    cmp    $32, %r8               /* a full 256-bit vector left? (4 x long) */
    jb     zerotail
    vmovups %ymm0, (%rcx)
    add    $32, %rcx
    sub    $32, %r8
    jmp    zerovec

zerotail:
    test   %r8, %r8
    jz     zerodone
    movq   $0, (%rcx)             /* zero one long at a time */
    add    $8, %rcx
    sub    $8, %r8
    jmp    zerotail

zerodone:
    /* rcx has advanced by nbins*8; back it up so it points at hist again */
    mov    %rdx, %rax
    shl    $3, %rax               /* rax = nbins*8 */
    sub    %rax, %rcx             /* rcx = hist (base) again */

    /* ---------- Phase 2: count elements ---------- */

    mov    %rdi, %r9
    and    $3, %r9                /* r9 = n % 4 (remainder count) */
    mov    %rdi, %r10
    shr    $2, %r10               /* r10 = n / 4 (quad count) */
    test   %r10, %r10
    jz     remnants

quad_loop:
    mov    0(%rsi), %rax          /* data[i+0] */
    mov    8(%rsi), %rdx          /* data[i+1] */
    incq   (%rcx,%rax,8)
    incq   (%rcx,%rdx,8)
    mov    16(%rsi), %rax         /* data[i+2] */
    mov    24(%rsi), %rdx         /* data[i+3] */
    incq   (%rcx,%rax,8)
    incq   (%rcx,%rdx,8)
    add    $32, %rsi              /* advance data pointer by 4 longs */
    dec    %r10
    jnz    quad_loop

remnants:
    test   %r9, %r9
    jz     done

rem_loop:
    mov    (%rsi), %rax           /* data[i] */
    incq   (%rcx,%rax,8)
    add    $8, %rsi
    dec    %r9
    jnz    rem_loop

done:
    vzeroupper
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
