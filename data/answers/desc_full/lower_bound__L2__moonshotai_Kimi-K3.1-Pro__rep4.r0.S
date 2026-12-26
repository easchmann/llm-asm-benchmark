    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # Convert q into an end pointer for the keys array.
    leaq    (%rcx,%rdx,8), %rdx

.Lquery:
    movq    (%rcx), %r10          # key
    xorl    %eax, %eax            # lo = 0
    movq    %rdi, %r11            # hi = n

.Lsearch:
    cmpq    %r11, %rax
    je      .Lfound               # lo == hi

    # mid = lo + (hi - lo) / 2
    movq    %r11, %r9
    subq    %rax, %r9
    shrq    $1, %r9
    addq    %rax, %r9

    # Signed comparison: sorted[mid] < key
    cmpq    %r10, (%rsi,%r9,8)
    jl      .Lgo_right

    movq    %r9, %r11             # hi = mid
    jmp     .Lsearch

.Lgo_right:
    leaq    1(%r9), %rax          # lo = mid + 1
    jmp     .Lsearch

.Lfound:
    movq    %rax, (%r8)
    addq    $8, %r8
    addq    $8, %rcx
    cmpq    %rdx, %rcx
    jne     .Lquery

    ret
    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
