    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

    # Outer loop over q keys
outer_loop:
    test    rdx, rdx
    je      .Ldone

    # Load current key
    mov     (rcx), r10          # r10 = key

    # Binary search for lower_bound of r10 in sorted[0..n-1]
    xor     r11, r11            # lo = 0
    mov     rax, rdi            # hi = n

.Lsearch:
    cmp     r11, rax            # lo < hi ?
    jge     .Lstore

    # mid = (lo + hi) >> 1
    add     rax, r11            # rax = lo + hi
    sar     rax, 1              # rax = (lo + hi) >> 1  (logical shift safe since non-negative)
    mov     r9, rax             # r9 = mid

    # Compare sorted[mid] with key
    lea     rsi, [rsi]          # rsi still points to sorted (we haven't modified it)
    mov     (rsi, r9, 8), rax   # load sorted[mid] into rax
    cmp     rax, r10            # sorted[mid] vs key
    jae     .Lhi_is_mid         # sorted[mid] >= key: hi = mid
    # sorted[mid] < key: lo = mid + 1
    add     r11, 1
    jmp     .Lsearch

.Lhi_is_mid:
    mov     rax, r9             # hi = mid
    jmp     .Lsearch

.Lstore:
    # Store lo (= r11) to idx
    mov     (r8), r11

    # Advance to next key
    add     rcx, 8
    add     r8, 8
    dec     rdx

    jmp     outer_loop

.Ldone:
    ret

    .size lower_bound, .-lower_bound
