    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # Arguments:
    #   rdi = n
    #   rsi = sorted
    #   rdx = q
    #   rcx = keys
    #   r8  = idx

    # Move count q to r9 (we'll need rdx as loop counter).
    movq    %rdx, %r9
    xorq    %rdx, %rdx              # t = 0

.Lkey_loop:
    cmpq    %rdx, %r9
    jle     .Ldone

    # Load key_t
    movq    (%rcx,%rdx,8), %r10

    # Binary search in sorted[0 .. n)
    xorq    %rax, %rax              # lo = 0
    movq    %rdi, %r11              # hi = n

.Lbin_loop:
    cmpq    %r11, %rax
    jge     .Lbin_done

    # mid = lo + (hi - lo) / 2
    movq    %r11, %r12
    subq    %rax, %r12
    shrq    $1, %r12
    addq    %rax, %r12              # r12 = mid

    # Compare sorted[mid] with key
    movq    (%rsi,%r12,8), %r13
    cmpq    %r10, %r13
    jge     .Lset_hi
    # sorted[mid] < key  =>  lo = mid + 1
    leaq    1(%r12), %rax
    jmp     .Lbin_loop

.Lset_hi:
    # sorted[mid] >= key  =>  hi = mid
    movq    %r12, %r11
    jmp     .Lbin_loop

.Lbin_done:
    # Result is in rax (lo)
    movq    %rax, (%r8,%rdx,8)
    incq    %rdx
    jmp     .Lkey_loop

.Ldone:
    ret

    .size lower_bound, .-lower_bound
