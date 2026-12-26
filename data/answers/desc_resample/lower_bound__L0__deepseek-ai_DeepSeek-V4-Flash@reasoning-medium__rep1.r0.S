    .file "lower_bound.S"
    .globl lower_bound
    .type lower_bound, @function
    .section .text

lower_bound:
    # System V calling convention:
    #   rdi = n
    #   rsi = sorted
    #   rdx = q
    #   rcx = keys
    #   r8  = idx

    movq %rdx, %rax          # rax = q (loop counter, we will decrement)

.Louter_loop:
    # Load key = keys[t]
    movq (%rcx), %r9

    # Binary search : lo in r10, hi in r11
    xorq %r10, %r10          # lo = 0
    movq %rdi, %r11          # hi = n

.Lbin_search_loop:
    # while (lo < hi)
    cmpq %r10, %r11          # compare hi - lo
    jle .Lbin_search_done    # if lo >= hi, exit

    # mid = lo + (hi - lo) / 2
    movq %r11, %rdx
    subq %r10, %rdx          # rdx = hi - lo
    shrq %rdx                # rdx = (hi - lo) / 2
    addq %r10, %rdx          # rdx = mid

    # if (sorted[mid] < key) -> lo = mid + 1 else hi = mid
    cmpq %r9, (%rsi, %rdx, 8)   # compare sorted[mid] with key
    jl  .Lset_lo             # if sorted[mid] < key (signed)
    movq %rdx, %r11          # hi = mid
    jmp .Lbin_search_loop

.Lset_lo:
    leaq 1(%rdx), %r10       # lo = mid + 1
    jmp .Lbin_search_loop

.Lbin_search_done:
    # idx[t] = lo
    movq %r10, (%r8)

    # Advance keys and idx pointers
    addq $8, %rcx
    addq $8, %r8

    # Decrement counter and loop if more elements
    decq %rax
    jnz .Louter_loop

    ret

.size lower_bound, .-lower_bound
.section .note.GNU-stack,"",@progbits
