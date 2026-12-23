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

    cmpq    %r11, %rax
    jge     .Lsearch_done       # n == 0 (not possible per contract)

.Lsearch_loop:
    movq    %r11, %r9           # mid = lo
    addq    %rax, %r9           # mid += hi
    shrq    $1, %r9             # mid >>= 1  (unsigned, lo+hi cannot overflow signed)

    cmpq    8(%rsi,%r9,8), %r10 # sorted[mid] ? key (signed)
    jl      .Lless              # if sorted[mid] < key

    # sorted[mid] >= key: hi = mid
    movq    %r9, %rax
    jmp     .Lcheck_loop

.Lless:
    # sorted[mid] < key: lo = mid + 1
    leaq    1(%r9), %r11

.Lcheck_loop:
    cmpq    %r11, %rax
    jl      .Lsearch_loop

.Lsearch_done:
    movq    %r11, (%r8)         # store result

    addq    $8, %rcx            # advance keys
    addq    $8, %r8             # advance idx
    decq    %rdx                # decrement q
    jnz     .Lkey_loop

.Ldone:
    ret

.size lower_bound, .-lower_bound
