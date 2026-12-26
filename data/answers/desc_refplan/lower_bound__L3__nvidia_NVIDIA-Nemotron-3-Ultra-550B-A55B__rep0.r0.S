.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    testq   %rdx, %rdx
    jz      .Lreturn

.Louter_loop:
    movq    (%rcx), %r10          # r10 = current key
    xorq    %r11, %r11            # r11 = lo = 0
    movq    %rdi, %rax            # rax = hi = n

.Lbinary_search:
    cmpq    %rax, %r11            # compare lo and hi
    jge     .Lsearch_done         # if lo >= hi, exit

    movq    %r11, %r9             # r9 = lo
    addq    %rax, %r9             # r9 = lo + hi
    shrq    $1, %r9               # r9 = mid = (lo + hi) >> 1

    cmpq    (%rsi,%r9,8), %r10    # compare sorted[mid] with key (signed)
    jl      .Lmove_lo             # if sorted[mid] < key, lo = mid + 1

    movq    %r9, %rax             # hi = mid
    jmp     .Lbinary_search

.Lmove_lo:
    leaq    1(%r9), %r11          # lo = mid + 1
    jmp     .Lbinary_search

.Lsearch_done:
    movq    %r11, (%r8)           # store result (lo) to idx

    addq    $8, %rcx              # advance keys pointer
    addq    $8, %r8               # advance idx pointer
    decq    %rdx                  # decrement remaining keys count
    jnz     .Louter_loop

.Lreturn:
    ret

.size lower_bound, .-lower_bound
