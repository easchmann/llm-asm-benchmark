/* histogram.S
 *
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 argument registers:
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * No calls, no stack frame, only caller-saved registers are used
 * (rax, rcx, rdx, rsi, rdi, r8, ymm0).
 */

    .text
    .globl  histogram
    .type   histogram, @function

histogram:
    /* ---------------- Phase 1: zero hist[0 .. nbins-1] ---------------- */
    vxorpd  %ymm0, %ymm0, %ymm0     /* ymm0 = four zeroed longs */
    movq    %rcx, %r8               /* r8 = write pointer into hist */

    cmpq    $4, %rdx                /* top-tested: skip if fewer than 4 bins */
    jb      .Lfill_tail_test
.Lfill_vec:
    vmovdqu %ymm0, (%r8)            /* hist[k..k+3] = 0, unaligned-safe */
    addq    $32, %r8
    subq    $4, %rdx
    cmpq    $4, %rdx
    jae     .Lfill_vec

.Lfill_tail_test:
    testq   %rdx, %rdx              /* 0..3 leftover bins */
    jz      .Lfill_done
.Lfill_tail:
    movq    $0, (%r8)
    addq    $8, %r8
    decq    %rdx
    jnz     .Lfill_tail

.Lfill_done:
    /* ---------------- Phase 2: hist[data[i]] += 1 ---------------- */
    /* n >= 1 is guaranteed, so a bottom-tested do-while needs no pre-check. */
.Lacc:
    movq    (%rsi), %rax            /* rax = data[i], the bin index */
    addq    $1, (%rcx,%rax,8)       /* hist[rax] += 1; scale 8 = sizeof(long) */
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lacc

    vzeroupper                      /* no AVX/SSE transition penalty for caller */
    ret

    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
