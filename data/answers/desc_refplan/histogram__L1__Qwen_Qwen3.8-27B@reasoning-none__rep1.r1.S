    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Arguments (System V ABI):
    #   rdi = n
    #   rsi = data
    #   rdx = nbins
    #   rcx = hist

    # We need to save n and hist pointers since we'll be clobbering rdi, rsi, rdx, rcx
    # Use caller-saved registers r8, r9, r10, r11 for our work

    mov     r8, rdi           # r8 = n
    mov     r9, rcx           # r9 = hist pointer
    # rsi = data (we'll keep using rsi for data)
    # rdx = nbins

    # Step 1: Clear hist[0..nbins-1]
    # Use rep stosq: set rdi = hist, rcx = nbins, eax = 0
    mov     rdi, r9           # rdi = hist
    mov     rcx, rdx          # rcx = nbins
    xor     eax, eax          # value to store is 0
    rep stosq                 # zeroes nbins qwords at [rdi], rdi += 8*nbins

    # After rep stosq:
    # rdi = hist + 8*nbins (we don't need it)
    # rcx = 0
    # We have r9 = hist, r8 = n, rsi = data

    # Step 2: Count
    # for i = 0; i < n; i++:
    #     val = data[i]
    #     hist[val] += 1

    xor     rax, rax          # rax = index i = 0

.count_loop:
    cmp     rax, r8           # compare i with n
    jae     .done             # if i >= n, we're done

    # Load data[i]
    mov     r10, [rsi + rax*8]   # r10 = data[i]

    # Increment hist[r10]
    lock incq [r9 + r10*8]

    inc     rax
    jmp     .count_loop

.done:
    ret

    .size histogram, .-histogram
