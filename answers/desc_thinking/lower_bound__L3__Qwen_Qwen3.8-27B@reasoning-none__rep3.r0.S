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
    mov     r15, rcx      # wait, rcx is keys. Let me re-read.
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    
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
    xor     rbx, rbx      # lo = 0
    mov     rdx, r12      # hi = n
    
.Lbsearch:
    # We need lo < hi
    cmp     rbx, rdx
    jae     .Lfound       # if lo >= hi, we're done
    
    # mid = (lo + hi) / 2
    # We need to be careful: (lo + hi) could overflow, but n is a long and
    # we're dealing with indices. Let's use mid = lo + (hi - lo) / 2
    sub     rsi, rbx      # rsi = hi - lo (temporary, clobbers rsi but we have r13)
    sar     rsi, 1        # rsi = (hi - lo) / 2
    add     rsi, rbx      # rsi = mid
    
    # Compare sorted[mid] with key (rax)
    mov     rdx, [r13 + rsi*8]  # rdx = sorted[mid]
    
    # If sorted[mid] < key, then lo = mid + 1
    # If sorted[mid] >= key, then hi = mid
    cmp     rdx, rax
    jge     .Lhi_update   # if sorted[mid] >= key, hi = mid
    
.Llo_update:
    add     rbx, rsi      # lo = mid (wait, this isn't right)
    # Actually: lo = mid + 1
    # mid was in rsi before we overwrote it? No, rsi is still mid.
    # Wait, I used rsi for mid. Let me re-plan.
    
    # Let me restart the binary search with cleaner register usage.
    # I'll use:
    # r10 = lo
    # r11 = hi
    # r9  = mid (temporary)
    # rax = key
    
    jmp .Lrestart_bsearch

.Lfound:
    # r10 = lo = the lower_bound position
    mov     [r15], r10    # store idx[i] = lo
    add     r15, 8        # advance idx pointer
    
    # Next key
    dec     rcx
    jne     .Lkey_loop
    
.Ldone:
    ret

.Lrestart_bsearch:
    # rax = key (already loaded)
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

.Lhi_update:
    # This was from the old plan, not used. Remove.
    nop
