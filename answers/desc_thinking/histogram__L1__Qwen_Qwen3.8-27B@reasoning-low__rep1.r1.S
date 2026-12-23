.globl histogram
.text
.type histogram, @function
.size histogram, . - histogram

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    push    rbx               # save callee-saved rbx

    mov     rbx, rdi          # rbx = n

    # Zero hist using rep stosq
    # rep stosq uses: rdi=dest, rax=value, rcx=count
    # It clobbers rdi, rax, rcx — so save hist pointer on stack
    push    rcx               # save hist pointer
    mov     rdi, rcx          # rdi = hist (destination)
    mov     rcx, rdx          # rcx = nbins (count)
    xor     rax, rax          # rax = 0 (value to store)
    rep stosq
    pop     rax               # rax = hist (restore)

    # Counting loop
    # rax = hist, rbx = n (remaining), rsi = data (current pointer)
.count_loop:
    mov     rdi, [rsi]        # rdi = data[i]
    mov     rcx, [rax + rdi*8]  # rcx = hist[data[i]]
    inc     rcx
    mov     [rax + rdi*8], rcx  # hist[data[i]] = rcx
    add     rsi, 8
    dec     rbx
    jnz     .count_loop

    pop     rbx               # restore rbx
    ret
