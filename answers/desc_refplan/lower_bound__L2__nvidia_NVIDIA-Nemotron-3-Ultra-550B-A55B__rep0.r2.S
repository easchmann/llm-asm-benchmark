.section .text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    # r10 = current key, r11 = lo, rax = hi, r9 = mid

    testq   %rdx, %rdx          # q >= 1 by contract, but handle gracefully
    jz      .Ldone

.Lkey_loop:
    movq    (%rcx), %r10        # load key
    xorq    %r11, %r11          # lo = 0
    movq    %rdi, %rax          # hi = n
    jmp     .Lcheck_loop        # enter loop condition check

.Lsearch_loop:
    movq    %r11, %r9           # mid = lo
    addq    %rax, %r9           # mid += hi
    shrq    $1, %r9             # mid >>= 1  (unsigned, lo+hi cannot overflow signed)

    cmpq    %r10, (%rsi,%r9,8)  # sorted[mid] - key (signed)
    jl      .Lless              # if sorted[mid] < key

    # sorted[mid] >= key: hi = mid
    movq    %r9, %rax
    jmp     .Lcheck_loop

.Lless:
    # sorted[mid] < key: lo = mid + 1
    leaq    1(%r9), %r11

.Lcheck_loop:
    cmpq    %rax, %r11          # compare lo and hi
    jl      .Lsearch_loop       # continue while lo < hi

    movq    %r11, (%r8)         # store result (lo)

    addq    $8, %rcx            # advance keys
    addq    $8, %r8             # advance idx
    decq    %rdx                # decrement q
    jnz     .Lkey_loop

.Ldone:
    ret

.size lower_bound, .-lower_bound
