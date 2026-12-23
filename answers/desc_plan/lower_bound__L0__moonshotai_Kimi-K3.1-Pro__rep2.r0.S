    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # Convert q into the one-past-the-end keys pointer.
    leaq    (%rcx,%rdx,8), %rdx

    .p2align 4
.Louter_loop:
    movq    (%rcx), %r9         # current key
    xorl    %r10d, %r10d        # lo = 0
    movq    %rdi, %r11          # hi = n

    .p2align 4
.Lsearch_loop:
    cmpq    %r10, %r11
    je      .Lsearch_done       # lo == hi

    # mid = lo + ((hi - lo) >> 1)
    movq    %r11, %rax
    subq    %r10, %rax
    shrq    $1, %rax
    addq    %r10, %rax

    # Compare sorted[mid] with the key as signed 64-bit values.
    cmpq    %r9, (%rsi,%rax,8)
    jl      .Lset_lo            # sorted[mid] < key

    movq    %rax, %r11          # hi = mid
    jmp     .Lsearch_loop

.Lset_lo:
    leaq    1(%rax), %r10       # lo = mid + 1
    jmp     .Lsearch_loop

.Lsearch_done:
    movq    %r10, (%r8)         # idx[t] = lo
    addq    $8, %rcx
    addq    $8, %r8
    cmpq    %rdx, %rcx
    jne     .Louter_loop

    ret
    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
