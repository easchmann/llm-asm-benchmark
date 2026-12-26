    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Parameters (System V AMD64 ABI):
    # rdi = n
    # rsi = sorted (const long *)
    # rdx = q
    # rcx = keys (const long *)
    # r8  = idx (long *)
    #
    # We need to be careful with clobbers. Let's save registers we clobber.
    # We'll use rbp as a frame pointer? No, leaf-ish but we need lots of registers.
    # Let's save r12, r13, r14, r15, and rbx as needed.
    # Actually, let's plan registers:
    # r12 = n (bound)
    # r13 = sorted base pointer
    # r14 = keys base pointer
    # r15 = idx base pointer
    # rcx = q (loop counter for keys)

    mov     r12, rdi      # r12 = n
    mov     r13, rsi      # r13 = sorted
    mov     r14, rcx      # r14 = keys
    mov     r15, r8       # r15 = idx

    # rcx will be used as the loop counter for q keys
    mov     rcx, rdx      # rcx = q (number of keys)

    # If q is 0, we're done (but q >= 1 per spec, still good)
    test    rcx, rcx
    je      .Ldone

.Lkey_loop:
    # Load current key
    mov     rax, [r14]    # rax = current key value
    add     r14, 8        # advance keys pointer

    # Binary search for lower_bound of rax in sorted[0..r12)
    # lo = 0, hi = r12 (n)
    xor     r10, r10      # lo = 0
    mov     r11, r12      # hi = n

.Lbs_loop:
    cmp     r10, r11
    jae     .Lbs_done

    # mid = lo + (hi - lo) / 2
    sub     r9, r10       # r9 = hi - lo (r9 is scratch)
    sar     r9, 1
    add     r9, r10       # r9 = mid

    # sorted[mid]
    mov     r8, [r13 + r9*8]

    # if sorted[mid] < key, lo = mid + 1, else hi = mid
    cmp     r8, rax
    jge     .Lbs_hi

    # lo = mid + 1
    add     r9, 1
    mov     r10, r9
    jmp     .Lbs_loop

.Lbs_hi:
    mov     r11, r9       # hi = mid
    jmp     .Lbs_loop

.Lbs_done:
    # r10 = lo = answer
    mov     [r15], r10
    add     r15, 8
    dec     rcx
    jne     .Lkey_loop
    ret

.Ldone:
    ret

    .size lower_bound, .-lower_bound
