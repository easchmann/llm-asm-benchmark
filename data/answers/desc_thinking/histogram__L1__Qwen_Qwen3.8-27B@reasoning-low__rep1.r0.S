.globl histogram
.text
.type histogram, @function
.size histogram, . - histogram

histogram:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Save hist pointer (rcx will be clobbered by rep stosq)
    mov     r8, rcx           # r8 = hist

    # Phase 1: Zero hist[0..nbins-1]
    mov     rax, rcx          # rax = destination (hist)
    mov     rcx, rdx          # rcx = element count (nbins)
    xor     ebx, ebx          # value to store = 0
    rep stosq                 # stores nbins zeroed 8-byte elements
    # After: rax = hist + nbins*8, rcx = 0
    # rdx (nbins) is preserved

    # Phase 2: Count histogram
    # rdi = n, rsi = data, r8 = hist
.count_loop:
    mov     rax, [rsi]        # rax = data[i]
    mov     rbx, [r8 + rax*8] # rbx = hist[data[i]]
    inc     rbx
    mov     [r8 + rax*8], rbx # hist[data[i]] = rbx
    add     rsi, 8
    dec     rdi
    jnz     .count_loop

    ret
