    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q
    # rcx = keys, r8 = idx

.Lquery:
    movq    (%rcx), %r9         # current key
    xorl    %r10d, %r10d        # lo = 0
    movq    %rdi, %r11          # hi = n

.Lbinary_search:
    cmpq    %r11, %r10
    jge     .Lfound             # lo >= hi

    movq    %r11, %rax
    subq    %r10, %rax          # hi - lo
    shrq    $1, %rax
    addq    %r10, %rax          # mid = lo + (hi - lo) / 2

    cmpq    %r9, (%rsi,%rax,8)
    jl      .Lgo_right          # sorted[mid] < key

    movq    %rax, %r11          # hi = mid
    jmp     .Lbinary_search

.Lgo_right:
    leaq    1(%rax), %r10       # lo = mid + 1
    jmp     .Lbinary_search

.Lfound:
    movq    %r10, (%r8)         # idx[t] = lo
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Lquery

    ret
    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
