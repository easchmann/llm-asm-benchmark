.section .text
.globl lower_bound
.type lower_bound, @function
.align 16
lower_bound:
    /* System V AMD64 ABI arguments:
     *   rdi = n (long)
     *   rsi = sorted (const long*)
     *   rdx = q (long)
     *   rcx = keys (const long*)
     *   r8  = idx (long*)
     *
     * Register assignment (all caller-saved):
     *   r10 = current key
     *   r11 = lo
     *   rax = hi
     *   r9  = mid
     */

    testq   %rdx, %rdx            # q == 0? (spec says q>=1, but be safe)
    jz      .Lend

.Louter:
    movq    (%rcx), %r10          # load key = keys[t]
    xorq    %r11, %r11            # lo = 0
    movq    %rdi, %rax            # hi = n

.Lloop:
    cmpq    %rax, %r11            # compare lo, hi
    jge     .Lstore               # if lo >= hi, binary search done

    leaq    (%r11,%rax), %r9      # mid = lo + hi (unsigned add, no overflow flag)
    shrq    $1, %r9               # mid >>= 1  (logical shift = divide by 2)

    cmpq    %r10, (%rsi,%r9,8)    # signed compare: sorted[mid] - key
    jl      .Lless                # if sorted[mid] < key (signed)

    /* sorted[mid] >= key */
    movq    %r9, %rax             # hi = mid
    jmp     .Lloop

.Lless:
    /* sorted[mid] < key */
    leaq    1(%r9), %r11          # lo = mid + 1
    jmp     .Lloop

.Lstore:
    movq    %r11, (%r8)           # idx[t] = lo
    addq    $8, %rcx              # advance keys pointer
    addq    $8, %r8               # advance idx pointer
    decq    %rdx                  # q--
    jnz     .Louter               # loop while q > 0

.Lend:
    retq

.size lower_bound, .-lower_bound
