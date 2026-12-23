    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Arguments (System V ABI):
    #   rdi = n
    #   rsi = data
    #   rdx = nbins
    #   rcx = hist

    # Save callee-saved registers we might use, but per plan we only use
    # caller-saved. However, let's be careful. The plan says only caller-saved
    # are used and nothing is saved. Let's stick to that but be aware that
    # rdi, rsi, rdx, rcx are all caller-saved. We need to be careful about
    # preserving them if we call functions, but we don't.
    # Actually, wait. The calling convention says we can clobber caller-saved
    # registers. So rax, rcx, rdx, rsi, rdi, r8-r11 are all fair game.
    
    # Step 1: Clear hist
    # We need to zero out nbins longs (8 bytes each) starting at hist (rcx).
    # Let's use a loop.
    # rax will be the counter for bins.
    # rdx = nbins
    # rcx = hist pointer

    mov     rax, rdx          # rax = nbins (loop counter)
    mov     r11, rcx          # r11 = hist pointer (keep it in r11 to avoid modifying rcx yet, or just use rcx)
    
    # Actually, let's just use rcx as the pointer and rdx as the count.
    # But we need to preserve rdx? No, rdx is caller-saved.
    # However, we need nbins for the second loop? No, the second loop uses n (rdi).
    # So we can clobber rdx.

    # Clear loop:
    # for b = 0; b < nbins; b++: hist[b] = 0
    # We can use rep stosq if we set es:rdi to hist and rcx to nbins.
    # But we don't want to modify es. We can use rep stosq by setting rdi=hist, rcx=nbins.
    # But rdi and rcx are inputs we might need later.
    # rdi = n, rcx = hist.
    # If we use rep stosq, we destroy rdi and rcx.
    # Let's save them or use a different approach.
    
    # Let's save n and hist in callee-saved registers? No, plan says only caller-saved.
    # Let's just save n and hist on the stack or in other caller-saved regs.
    # We have r8, r9, r10, r11 available.
    
    mov     r8, rdi           # r8 = n (save n)
    mov     r9, rcx           # r9 = hist (save hist)
    
    # Now zero out hist[0..nbins-1]
    # rcx = nbins, rdi = hist
    mov     rdi, rcx          # rdi = hist
    mov     rcx, rdx          # rcx = nbins
    xor     eax, eax          # eax = 0
    rep stosq                 # zeroes nbins qwords at [rdi], rdi += 8*nbins
    
    # Now r9 = hist, r8 = n
    # We need to reset the pointer to hist for the counting loop.
    # rep stosq modified rdi and rcx. rdi is now hist + 8*nbins.
    # rcx is now 0.
    
    # Step 2: Count
    # for i = 0; i < n; i++:
    #     val = data[i]
    #     hist[val] += 1
    
    # r8 = n (counter)
    # r9 = hist (base pointer)
    # rsi = data (base pointer)
    
    # We need a loop counter. Let's use rax.
    mov     rax, r8           # rax = n
    
.count_loop:
    test    rax, rax
    jz      .done
    
    # i = r8 - rax (since rax counts down, or we can just use rax as index)
    # Let's use rax as the index from 0 to n-1.
    # Or simpler: r8 is count, decrement it.
    # Let's re-initialize.
    
    # Actually, let's use r10 as the index i.
    xor     r10, r10          # r10 = 0 (index)
    
.count_loop2:
    cmp     r10, r8           # compare index with n
    jae     .done
    
    # Load data[i]
    # data is at rsi
    # data[i] is at [rsi + r10*8]
    mov     r11, [rsi + r10*8]   # r11 = data[i]
    
    # Increment hist[data[i]]
    # hist is at r9
    # hist[r11] is at [r9 + r11*8]
    lock incq [r9 + r11*8]
    
    inc     r10
    jmp     .count_loop2

.done:
    ret

    .size histogram, .-histogram
