    .text
    .globl lower_bound
    .type lower_bound, @function
    .p2align 4
lower_bound:
    # rdi = n, rsi = sorted, rdx = q
    # rcx = keys, r8 = idx

.Lquery:
    movq    (%rcx), %rax          # rax = current key
    xorl    %r9d, %r9d            # lo = 0
    movq    %rdi, %r10            # hi = n

    # n >= 1, so the first iteration is always valid.
    .p2align 4
.Lsearch:
    leaq    (%r9,%r10), %r11
    shrq    $1, %r11              # mid = (lo + hi) / 2

    # Compare sorted[mid] with the key, preserving the flags for
    # both conditional moves below.
    cmpq    %rax, (%rsi,%r11,8)

    # If sorted[mid] >= key: hi = mid.
    cmovge  %r11, %r10

    # If sorted[mid] < key: lo = mid + 1.
    # LEA and CMOV do not modify the comparison flags.
    leaq    1(%r11), %r11
    cmovl   %r11, %r9

    cmpq    %r10, %r9
    jl      .Lsearch              # continue while lo < hi

    movq    %r9, (%r8)            # idx[t] = lo
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jne     .Lquery

    ret
    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
