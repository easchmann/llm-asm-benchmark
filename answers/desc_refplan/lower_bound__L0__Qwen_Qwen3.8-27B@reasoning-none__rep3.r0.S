# x86-64 Linux, System V calling convention
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

    .text
    .globl lower_bound

lower_bound:
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8 = idx
    
    # Use rdx as the loop counter for keys
    # Save n in a register that we can reuse
    # r11 = lo, rax = hi, r9 = mid, r10 = key
    
    test rdx, rdx
    jle .done

    # Outer loop: for each key
    # rcx points to current key
    # r8 points to current idx slot
    
    # We need to preserve rdi (n) across iterations
    # Let's use r10 for key, r11 for lo, rax for hi, r9 for mid
    # We'll use r12 to store n for the inner loop
    
    # Actually, let's just keep n in rdi and be careful
    # We'll re-derive or save n properly
    
    # Let me restructure: use r12 = n (since we need it repeatedly)
    mov r12, rdi        # r12 = n
    
.outer_loop:
    # Load key
    mov r10, [rcx]      # r10 = keys[t]
    
    # Initialize lo = 0, hi = n
    xor r11, r11        # lo = 0
    mov rax, r12        # hi = n
    
.inner_loop:
    # while (lo < hi)
    cmp r11, rax
    jge .inner_done
    
    # mid = lo + (hi - lo) / 2
    # (hi - lo) / 2 = ((hi - lo) >> 1)
    sub r9, r11         # r9 = hi - lo  (r9 is used as temp)
    mov r9, rax
    sub r9, r11         # r9 = hi - lo
    shr r9, 1           # r9 = (hi - lo) / 2
    add r9, r11         # r9 = mid
    
    # sorted[mid] = sorted + 8*mid
    mov rax, [rsi + r9*8]   # rax = sorted[mid]
    
    # if sorted[mid] < keys[t]
    cmp rax, r10
    jl .go_lo
    
    # else hi = mid
    mov rax, r9
    jmp .inner_loop
    
.go_lo:
    # lo = mid + 1
    lea r11, [r9 + 1]
    jmp .inner_loop
    
.inner_done:
    # idx[t] = lo
    mov [r8], r11
    
    # Advance pointers
    add rcx, 8
    add r8, 8
    dec rdx
    
    jg .outer_loop

.done:
    ret
