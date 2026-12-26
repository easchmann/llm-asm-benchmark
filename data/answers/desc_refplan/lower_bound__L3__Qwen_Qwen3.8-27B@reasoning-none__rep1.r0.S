    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx

    mov     r12, rdi      # r12 = n
    mov     r13, rsi      # r13 = sorted base pointer

    # Outer loop: for each key
    .Louter_loop:
    test    rdx, rdx
    jle     .Ldone

    # Load current key
    mov     r10, (rcx)    # r10 = key

    # Binary search for lower_bound in sorted[0..n)
    # lo = 0, hi = n
    xor     r11, r11      # r11 = lo = 0
    mov     rax, r12      # rax = hi = n

    .Linner_loop:
    cmp     r11, rax      # lo < hi?
    jge     .Linner_done

    # mid = (lo + hi) >> 1
    mov     r9, r11       # r9 = lo
    add     r9, rax       # r9 = lo + hi
    shr     r9, 1         # r9 = mid

    # Load sorted[mid] into r14
    # Address = r13 + 8 * r9
    lea     r14, [r13 + r9*8]
    mov     r14, (r14)    # r14 = sorted[mid]

    # Compare sorted[mid] (r14) with key (r10)
    cmp     r14, r10      # compare sorted[mid] with key
    jl      .Lgo_lo        # if sorted[mid] < key (signed), then lo = mid + 1

    # sorted[mid] >= key, so hi = mid
    mov     rax, r9       # hi = mid
    jmp     .Linner_loop

.Lgo_lo:
    # lo = mid + 1
    add     r9, 1
    mov     r11, r9       # lo = mid + 1
    jmp     .Linner_loop

.Linner_done:
    # r11 = lo is the lower_bound
    mov     (r8), r11     # store result in idx

    # Advance pointers
    add     rcx, 8
    add     r8, 8
    dec     rdx

    jmp     .Louter_loop

.Ldone:
    ret
