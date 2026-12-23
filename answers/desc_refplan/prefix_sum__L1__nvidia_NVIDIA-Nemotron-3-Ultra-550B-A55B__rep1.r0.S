/* prefix_sum.S
 * Computes inclusive prefix sum of an array of 64-bit integers.
 * void prefix_sum(long n, const long *a, long *out)
 *
 * System V AMD64 ABI: n in %rdi, a in %rsi, out in %rdx.
 * Only caller-saved registers are used.
 */

.text
.globl prefix_sum
.type   prefix_sum, @function

prefix_sum:
    /* rax = running sum = 0 */
    xorq    %rax, %rax
    /* rcx = index i = 0 */
    xorq    %rcx, %rcx

.Lloop:
    /* load a[i] */
    movq    (%rsi, %rcx, 8), %r8
    /* add to running sum */
    addq    %r8, %rax
    /* store sum to out[i] */
    movq    %rax, (%rdx, %rcx, 8)
    /* increment index */
    incq    %rcx
    /* compare with n */
    cmpq    %rdi, %rcx
    /* loop if i < n */
    jl      .Lloop

    ret

.size   prefix_sum, .-prefix_sum
