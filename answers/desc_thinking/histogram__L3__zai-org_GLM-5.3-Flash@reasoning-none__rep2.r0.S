/* call-id: 390114 */
/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 argument registers:
 *   %rdi = n        (number of elements in data,  >= 1)
 *   %rsi = data     (values guaranteed to be in [0, nbins-1])
 *   %rdx = nbins    (number of bins, >= 1)
 *   %rcx = hist     (output histogram, contents undefined on entry)
 *
 * Pass 1 zeroes hist (SIMD 32-byte stores + scalar tail),
 * Pass 2 does hist[data[i]]++ (unrolled memory read-modify-add,
 * which is self-atomic, so duplicates inside one group are safe).
 *
 * Only caller-saved registers (rax, rcx, rdx, rsi, rdi, r8-r11) are used,
 * so nothing needs to be saved.  No branches on constant sizes: both n
 * and nbins are handled for any runtime value.
 */

    .text
    .globl  histogram
    .type   histogram, @function
    .align  16

histogram:
    /* ---------------- Pass 1: clear hist[0 .. nbins-1] ---------------- */
    xor     %eax, %eax                  /* %rax = 0 (zero constant)        */
    mov     %rdx, %r10
    shl     $3, %r10                    /* %r10 = bytes to clear = nbins*8 */
    mov     %r10, %r11
    shr     $5, %r11                    /* %r11 = full 32-byte chunks      */
    and     $31, %r10d                  /* %r10 = tail bytes (0/8/16/24)   */

    vpxor   %xmm0, %xmm0, %xmm0         /* zeroed vector (VEX: also ymm0)  */
    mov     %rcx, %r8                   /* %r8 = running store pointer     */

    test    %r11, %r11
    jz      .Lzero_tail
.Lzero_vec:
    vmovdqu %ymm0, (%r8)                /* clear 32 bytes                  */
    add     $32, %r8
    dec     %r11
    jnz     .Lzero_vec
.Lzero_tail:
    test    %r10, %r10
    jz      .Lcount
.Lzero_scalar:
    mov     %rax, (%r8)                 /* clear 8 bytes                   */
    add     $8, %r8
    sub     $8, %r10
    jnz     .Lzero_scalar

    /* ---------------- Pass 2: hist[data[i]]++ for all i ---------------- */
    /* %rcx stays as the hist base pointer below.                         */
.Lcount:
    mov     %rdi, %r8
    shr     $2, %r8                     /* %r8 = n / 4 full groups         */
    jz      .Lremainder

.Lcount4:
    mov     0(%rsi),  %rax
    mov     8(%rsi),  %r9
    mov     16(%rsi), %r10
    mov     24(%rsi), %r11
    addq    $1, (%rcx, %rax, 8)
    addq    $1, (%rcx, %r9,  8)         /* direct-bin increments; safe     */
    addq    $1, (%rcx, %r10, 8)         /* even if two bins in this group  */
    addq    $1, (%rcx, %r11, 8)         /* are identical (RMW is atomic)   */
    add     $32, %rsi
    dec     %r8
    jnz     .Lcount4

.Lremainder:
    and     $3, %edi                    /* %rdi = n & 3 (n itself consumed) */
    jz      .Ldone
.Lremainder_loop:
    mov     (%rsi), %rax
    addq    $1, (%rcx, %rax, 8)
    add     $8, %rsi
    dec     %edi
    jnz     .Lremainder_loop

.Ldone:
    xor     %eax, %eax
    vzeroupper                          /* restore clean SSE state         */
    ret

    .size   histogram, .-histogram
    .section .note.GNU-stack, "", @progbits
