.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    /* System V calling convention:
     * rdi = n
     * rsi = sorted
     * rdx = q
     * rcx = keys
     * r8  = idx
     * All are caller-saved, we can modify them freely.
     * We use:
     *   rdx as remaining-key counter
     *   rcx as current key pointer
     *   r8  as current idx pointer
     *   r10 holds the current key
     *   r11 = lo
     *   rax = hi
     *   r9  = mid
     */

.Louter_loop:
    testq   %rdx, %rdx          # if q == 0, we are done
    jz      .Lend

    movq    (%rcx), %r10        # load current key
    xorq    %r11, %r11          # lo = 0
    movq    %rdi, %rax          # hi = n

.Linner_loop:
    cmpq    %r11, %rax          # compare lo and hi
    jge     .Linner_done        # if lo >= hi, break

    movq    %r11, %r9           # mid = lo
    addq    %rax, %r9           # mid += hi
    shrq    $1, %r9             # mid >>= 1  (mid = (lo+hi)/2)

    cmpq    (%rsi,%r9,8), %r10  # key - sorted[mid] (signed)
    jg      .Lless              # if key > sorted[mid] -> sorted[mid] < key

    movq    %r9, %rax           # hi = mid
    jmp     .Linner_loop

.Lless:
    leaq    1(%r9), %r11        # lo = mid + 1
    jmp     .Linner_loop

.Linner_done:
    movq    %r11, (%r8)         # store result (lo) to idx

    addq    $8, %rcx            # advance keys pointer
    addq    $8, %r8             # advance idx pointer
    decq    %rdx                # decrement remaining keys
    jmp     .Louter_loop

.Lend:
    ret

.size lower_bound, .-lower_bound
