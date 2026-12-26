.section .text
.globl lower_bound
.type lower_bound, @function
.p2align 4
lower_bound:
    /* Arguments (System V AMD64 ABI):
     *   rdi = n (long)
     *   rsi = sorted (const long*)
     *   rdx = q (long)
     *   rcx = keys (const long*)
     *   r8  = idx (long*)
     */

.Lquery_loop:
    /* Load current key */
    movq (%rcx), %r9

    /* Initialize binary search bounds: lo = 0, hi = n */
    xorq %r10, %r10        # lo = 0
    movq %rdi, %r11        # hi = n

.Lbinary_loop:
    /* while (lo < hi) */
    cmpq %r11, %r10        # compare lo (r10) with hi (r11)
    jge .Lbinary_done      # if lo >= hi, exit loop

    /* mid = lo + (hi - lo) / 2 */
    movq %r11, %rax        # rax = hi
    subq %r10, %rax        # rax = hi - lo
    shrq $1, %rax          # rax = (hi - lo) / 2
    addq %r10, %rax        # rax = mid

    /* Compare sorted[mid] with key */
    cmpq %r9, (%rsi, %rax, 8)
    jl .Lset_lo            # if sorted[mid] < key -> lo = mid + 1

    /* else hi = mid */
    movq %rax, %r11
    jmp .Lbinary_loop

.Lset_lo:
    /* lo = mid + 1 */
    leaq 1(%rax), %r10
    jmp .Lbinary_loop

.Lbinary_done:
    /* Store result lo (in r10) to idx */
    movq %r10, (%r8)

    /* Advance to next query */
    addq $8, %rcx          # keys++
    addq $8, %r8           # idx++
    decq %rdx              # q--
    jnz .Lquery_loop

    ret
.size lower_bound, .-lower_bound
