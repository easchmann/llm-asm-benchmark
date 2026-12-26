/* lower_bound.S - x86-64 implementation of lower_bound */
#include <linux/unistd.h>

.text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    /* Registers (System V ABI):
     *   rdi = n
     *   rsi = sorted
     *   rdx = q
     *   rcx = keys
     *   r8  = idx
     * We use:
     *   rdx as outer loop counter (remaining keys)
     *   rcx as current key pointer (advances by 8)
     *   r8  as current idx pointer (advances by 8)
     *   r10 = current key
     *   r11 = lo
     *   rax = hi
     *   r9  = mid
     */
    testq   %rdx, %rdx
    jle     .Lend                 /* q <= 0 (should not happen per spec) */

.Louter_loop:
    movq    (%rcx), %r10          /* load current key */
    xorq    %r11, %r11            /* lo = 0 */
    movq    %rdi, %rax            /* hi = n */

.Linner_loop:
    cmpq    %r11, %rax
    jle     .Linner_done          /* if (lo >= hi) break */

    /* mid = lo + (hi - lo) / 2 */
    movq    %rax, %r9
    subq    %r11, %r9
    shrq    $1, %r9
    addq    %r11, %r9

    /* if (sorted[mid] < key) lo = mid + 1; else hi = mid; */
    cmpq    %r10, (%rsi, %r9, 8)  /* compare key with sorted[mid] */
    jl      .Lless
    movq    %r9, %rax             /* hi = mid */
    jmp     .Linner_loop

.Lless:
    leaq    1(%r9), %r11          /* lo = mid + 1 */
    jmp     .Linner_loop

.Linner_done:
    movq    %r11, (%r8)           /* store result */
    addq    $8, %rcx              /* advance keys pointer */
    addq    $8, %r8               /* advance idx pointer */
    decq    %rdx
    jne     .Louter_loop

.Lend:
    ret

.size lower_bound, .-lower_bound
