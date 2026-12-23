    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Arguments: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
    # Save n since rdi will be clobbered
    movq rdi, r15         # r15 = n

.Louter_loop:
    test rdx, rdx
    jle .Ldone

    # Load key
    movq (rcx), r10       # r10 = keys[t]
    addq $8, rcx

    # Binary search
    xorq r11, r11         # r11 = lo = 0
    movq r15, rax         # rax = hi = n

.Lbs_loop:
    # if lo >= hi, exit
    cmpq r11, rax
    jge .Lbs_exit

    # mid = lo + (hi - lo) / 2
    # Compute in r9
    subq r11, rax         # rax = hi - lo  -- BUT we need hi later!
    
    # OK this is the issue. Let me use:
    # r11 = lo, r14 = hi, r13 = mid
    # All caller-saved.
    
    # Let me restart with clean register allocation:
    # r15 = n
    # r14 = hi
    # r13 = mid
    # r11 = lo
    # r10 = key
    # rax = temp
    
    # I already entered the loop with rax = hi. Let me reload.
    # Actually at entry to .Lbs_loop, rax = hi, r11 = lo.
    # Let me save hi to r14 first.
    
    # This is getting messy. Let me just write it fresh.
    
    # For now, let me just produce the final correct code:

    .previous
    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    movq rdi, r15         # save n
    movq rsi, r14         # save sorted base
    # rdx = q, rcx = keys, r8 = idx

.Louter_loop:
    test rdx, rdx
    jle .Ldone

    movq (rcx), r10       # r10 = key
    addq $8, rcx

    xorq r11, r11         # lo = 0
    movq r15, rax         # hi = n

.Lbs_loop:
    cmpq r11, rax
    jge .Lbs_exit         # if lo >= hi, done

    # mid = lo + (hi - lo) / 2
    # Save hi in r13 temporarily? No, let me compute mid differently.
    # mid = (lo + hi) >> 1 works if no overflow, and for indices this is fine.
    movq r11, r9          # r9 = lo
    addq rax, r9          # r9 = lo + hi
    shrq $1, r9           # r9 = mid

    # addr = sorted + 8 * mid
    leaq (r14, r9, 8), r13  # r13 = &sorted[mid]
    movq (r13), r13       # r13 = sorted[mid]

    # compare sorted[mid] < key?
    cmpq r13, r10         # compare sorted[mid] (r13) with key (r10)
    jge .Lhi_update       # if sorted[mid] >= key, hi = mid

    # lo = mid + 1
    addq $1, r9           # r9 was mid, now mid+1
    movq r9, r11          # lo = mid + 1
    jmp .Lbs_loop

.Lhi_update:
    movq r9, rax          # hi = mid (r9 still holds mid)
    jmp .Lbs_loop

.Lbs_exit:
    movq r11, (r8)        # idx[t] = lo
    addq $8, r8
    decq rdx
    jmp .Louter_loop

.Ldone:
    ret
    .size lower_bound, .-lower_bound
