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

    mov     r12, rdi      # r12 = n
    mov     r13, rsi      # r13 = sorted
    mov     r14, rcx      # r14 = keys
    mov     r15, r8       # r15 = idx

    mov     rcx, rdx      # rcx = q (number of keys)

    test    rcx, rcx
    je      .Ldone

.Lkey_loop:
    mov     rax, [r14]    # rax = current key value
    add     r14, 8        # advance keys pointer

    # Binary search for lower_bound of rax in sorted[0..r12)
    xor     r10, r10      # lo = 0
    mov     r11, r12      # hi = n

.Lbs_loop:
    cmp     r10, r11
    jae     .Lbs_done

    # mid = lo + (hi - lo) / 2
    sub     r9, r10       # r9 = hi - lo
    sar     r9, 1
    add     r9, r10       # r9 = mid

    mov     r8, [r13 + r9*8]

    cmp     r8, rax
    jge     .Lbs_hi

    add     r9, 1
    mov     r10, r9
    jmp     .Lbs_loop

.Lbs_hi:
    mov     r11, r9
    jmp     .Lbs_loop

.Lbs_done:
    mov     [r15], r10
    add     r15, 8
    dec     rcx
    jne     .Lkey_loop
    ret

.Ldone:
    ret

    .size lower_bound, .-lower_bound
