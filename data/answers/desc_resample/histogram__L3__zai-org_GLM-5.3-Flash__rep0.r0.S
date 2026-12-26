/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 calling convention:
 *   rdi = n
 *   rsi = data
 *   rdx = nbins
 *   rcx = hist
 *
 * Zeroes hist[0..nbins-1], then counts occurrences of each value in data.
 * Only plain integer instructions are needed; no SIMD is required for
 * this workload since the histogram increments are inherently serial
 * dependent on the loaded values.
 */
    .text
    .globl histogram
    .type  histogram, @function
histogram:
    /* Save working copies of the arguments in callee-clobbered regs
       so they survive the rep stosq (which scribbles rdi/rcx/rax). */
    mov    %rsi, %r8            /* r8 = data pointer */
    mov    %rdi, %r9            /* r9 = n (remaining element count) */
    mov    %rcx, %r10           /* r10 = hist base pointer */

    /* ---- Zero hist[0..nbins-1] with rep stosq ---- */
    mov    %rcx, %rdi           /* rdi = hist */
    mov    %rdx, %rcx           /* rcx = nbins (qword count) */
    xor    %eax, %eax           /* rax = 0 */
    rep stosq                   /* fill nbins qwords at hist with 0 */

    /* ---- Counting loop, unrolled by 2 ---- */

    /* Peel one element if n is odd so the main loop sees an even count. */
    test   $1, %r9
    jz     .Leven
    mov    (%r8), %rax
    incq   (%r10,%rax,8)
    add    $8, %r8
    dec    %r9                  /* now even; may be 0 */
.Leven:
    cmp    $2, %r9
    jb     .Ldone               /* nothing left to process */

.Lloop2:
    mov    (%r8), %rax
    incq   (%r10,%rax,8)
    mov    8(%r8), %rax
    incq   (%r10,%rax,8)
    add    $16, %r8
    sub    $2, %r9
    jne    .Lloop2

.Ldone:
    ret
    .size histogram, .-histogram
