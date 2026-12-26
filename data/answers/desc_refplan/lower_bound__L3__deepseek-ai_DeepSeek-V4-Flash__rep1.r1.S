.globl lower_bound
lower_bound:
    testq   %rdx, %rdx
    jz      .Ldone

.Lkey_loop:
    movq    (%rcx), %r10          # load current key
    xorl    %r11d, %r11d          # lo = 0
    movq    %rdi, %rax            # hi = n

.Lsearch_loop:
    cmpq    %r11, %rax
    jbe     .Lstore_lo            # lo >= hi → done

    leaq    (%r11, %rax), %r9
    shrq    $1, %r9               # mid = (lo + hi) >> 1
    movq    %r9, %rdx             # save mid in rdx (we'll restore it later)

    movq    (%rsi, %rdx, 8), %r9  # sorted[mid]
    cmpq    %r10, %r9
    jge     .Lset_hi              # if sorted[mid] >= key → hi = mid

    # sorted[mid] < key → lo = mid + 1
    leaq    1(%rdx), %r11         # lo = mid + 1
    jmp     .Lsearch_loop

.Lset_hi:
    movq    %rdx, %rax            # hi = mid
    jmp     .Lsearch_loop

.Lstore_lo:
    movq    %r11, (%r8)           # store result
    addq    $8, %rcx              # advance keys
    addq    $8, %r8               # advance idx
    decq    %rdx                  # decrement remaining count
    jnz     .Lkey_loop

.Ldone:
    ret
