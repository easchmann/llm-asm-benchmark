.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    # Arguments per System V AMD64 ABI:
    #   rdi = n
    #   rsi = sorted
    #   rdx = q
    #   rcx = keys
    #   r8  = idx

    # Move q to rdi (outer loop counter); n no longer needed after hi init
    mov     rax, rdi        # rax = hi = n
    mov     rdi, rdx        # rdi = q (remaining keys)

    test    rdi, rdi
    jz      .Lreturn

.Louter_loop:
    mov     r10, [rcx]      # r10 = current key

    xor     r11, r11        # r11 = lo = 0
    # rax already = hi = n

.Linner_loop:
    cmp     r11, rax        # while (lo < hi)
    jge     .Lstore_result

    mov     r9, rax         # r9 = hi
    sub     r9, r11         # r9 = hi - lo
    sar     r9, 1           # r9 = (hi - lo) / 2  (arithmetic shift)
    add     r9, r11         # r9 = mid = lo + (hi - lo)/2

    mov     rdx, [rsi + r9*8]   # rdx = sorted[mid]  (rdx used as temp)

    cmp     rdx, r10            # if (sorted[mid] < key) signed
    jl      .Lmove_lo

    # else hi = mid
    mov     rax, r9
    jmp     .Linner_loop

.Lmove_lo:
    # lo = mid + 1
    lea     r11, [r9 + 1]
    jmp     .Linner_loop

.Lstore_result:
    mov     [r8], r11       # idx[t] = lo

    add     rcx, 8          # advance keys pointer
    add     r8, 8           # advance idx pointer
    dec     rdi             # decrement remaining keys
    jnz     .Louter_loop

.Lreturn:
    ret
.size lower_bound, .-lower_bound
