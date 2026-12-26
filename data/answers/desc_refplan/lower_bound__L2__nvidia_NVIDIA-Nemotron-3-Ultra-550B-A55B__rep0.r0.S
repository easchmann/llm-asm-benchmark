.section .text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    # r10 = current key, r11 = lo, rax = hi, r9 = mid

    test    rdx, rdx          # q >= 1 by contract, but handle gracefully
    jz      .Ldone

.Lkey_loop:
    mov     r10, [rcx]        # load key
    xor     r11, r11          # lo = 0
    mov     rax, rdi          # hi = n

    cmp     r11, rax
    jge     .Lsearch_done     # n == 0 (not possible per contract)

.Lsearch_loop:
    mov     r9, r11           # mid = lo
    add     r9, rax           # mid += hi
    shr     r9, 1             # mid >>= 1  (unsigned, lo+hi cannot overflow signed)

    cmp     QWORD PTR [rsi + r9*8], r10   # sorted[mid] ? key (signed)
    jl      .Lless            # if sorted[mid] < key

    # sorted[mid] >= key: hi = mid
    mov     rax, r9
    jmp     .Lcheck_loop

.Lless:
    # sorted[mid] < key: lo = mid + 1
    lea     r11, [r9 + 1]

.Lcheck_loop:
    cmp     r11, rax
    jl      .Lsearch_loop

.Lsearch_done:
    mov     [r8], r11         # store result

    add     rcx, 8            # advance keys
    add     r8, 8             # advance idx
    dec     rdx               # decrement q
    jnz     .Lkey_loop

.Ldone:
    ret

.size lower_bound, .-lower_bound
