    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

.Lkey_loop:
    movq    (%rcx), %r9         # current key
    xorl    %r10d, %r10d        # lo = 0
    movq    %rdi, %r11          # hi = n

.Lsearch_loop:
    cmpq    %r11, %r10
    jae     .Lstore_result      # search finished when lo >= hi

    # mid = lo + (hi - lo) / 2
    movq    %r11, %rax
    subq    %r10, %rax
    shrq    $1, %rax
    addq    %r10, %rax

    # Compare sorted[mid] with the key.
    cmpq    %r9, (%rsi,%rax,8)
    jl      .Lgo_right          # sorted[mid] < key

    movq    %rax, %r11          # hi = mid
    jmp     .Lsearch_loop

.Lgo_right:
    leaq    1(%rax), %r10       # lo = mid + 1
    jmp     .Lsearch_loop

.Lstore_result:
    movq    %r10, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jne     .Lkey_loop

    ret
    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
