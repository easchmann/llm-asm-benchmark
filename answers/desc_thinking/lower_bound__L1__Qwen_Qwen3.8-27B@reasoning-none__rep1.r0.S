	.text
	.globl lower_bound
	.type lower_bound, @function
lower_bound:
    # void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
    # System V ABI:
    #   rdi = n
    #   rsi = sorted
    #   rdx = q
    #   rcx = keys
    #   r8  = idx
    # return: void (nothing)

    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save arguments
    mov %rdi, %r12   # r12 = n
    mov %rsi, %r13   # r13 = sorted
    mov %rdx, %r14   # r14 = q
    mov %rcx, %r15   # r15 = keys
    # r8 = idx, but we need to preserve it; let's save it
    # Actually r8 is caller-saved in SysV? Let me check:
    # Caller-saved: rax, rcx, rdx, rsi, rdi, r8-r11
    # So we need to save r8 if we use it as callee
    # Let's use a different approach

    # Let me reorganize: save all volatile registers we use
    # We'll use: rbx, r12, r13, r14, r15 as callee-saved
    # r12 = n, r13 = sorted, r14 = q, r15 = keys
    # We need idx pointer - let's save it in another way
    # Since r8 is volatile, let's copy it to a callee-saved reg
    # But we already used r12-r15. Let's use rbp area or another.

    # Actually, let's restart the register allocation more carefully.
    # Callee-saved: rbx, rbp, r12-r15
    # We'll use:
    #   rbx = idx pointer
    #   r12 = n
    #   r13 = sorted
    #   r14 = q (remaining iterations)
    #   r15 = keys pointer

    mov %r8, %rbx   # rbx = idx

    # Now loop over each query
    # For each query, do binary search in sorted[0..n) for lower_bound of keys[t]

    # r14 = q (number of queries remaining)
    # We'll iterate t from 0 to q-1
    # For each t:
    #   lo = 0, hi = n
    #   while lo < hi:
    #       mid = (lo + hi) / 2
    #       if sorted[mid] >= keys[t]: hi = mid
    #       else: lo = mid + 1
    #   idx[t] = lo

    # Let's use a loop
    # t = 0 initially
    # We can use a counter in a register

    xor %rax, %rax   # rax = t (query index)
    # r14 = q

    # Check if q == 0 (but problem says q >= 1, so we're fine)

L_outer:
    # t = rax
    # If rax >= r14 (q), break
    cmp %rax, %r14
    jge L_done

    # Get key = keys[t] = keys + t * 8
    lea (%r15, %rax, 8), %rcx   # rcx = &keys[t]
    mov (%rcx), %rdi            # rdi = keys[t]

    # Binary search for lower_bound of rdi in sorted[0..n)
    # r12 = n
    # r13 = sorted
    # lo = 0, hi = n

    xor %rsi, %rsi              # rsi = lo = 0
    mov %r12, %r8               # r8 = hi = n

L_binsearch:
    # while rsi < r8:
    cmp %rsi, %r8
    jge L_bs_done               # if lo >= hi, done

    # mid = (lo + hi) / 2
    # mid = (rsi + r8) >> 1
    add %rsi, %r8
    shr $1, %r8
    # But we need original hi! Let's save it.
    # Let me redo: we need to preserve hi.

    # Better: compute mid without destroying r8
    mov %rsi, %rcx
    add %r8, %rcx
    shr $1, %rcx
    # rcx = mid

    # sorted[mid] = sorted + mid * 8
    lea (%r13, %rcx, 8), %rdx
    mov (%rdx), %rdx            # rdx = sorted[mid]

    # Compare sorted[mid] >= keys[t] (rdi)
    # For signed comparison
    cmp %rdi, %rdx
    jge L_go_left                # if sorted[mid] >= keys[t], hi = mid

    # else lo = mid + 1
    add $1, %rcx
    mov %rcx, %rsi
    jmp L_binsearch

L_go_left:
    # hi = mid
    mov %rcx, %r8
    jmp L_binsearch

L_bs_done:
    # rsi = lo = answer
    # idx[t] = rsi
    lea (%rbx, %rax, 8), %rcx
    mov %rsi, (%rcx)

    # Next query
    add $1, %rax
    jmp L_outer

L_done:
    # Cleanup
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

	.size lower_bound, .-lower_bound
