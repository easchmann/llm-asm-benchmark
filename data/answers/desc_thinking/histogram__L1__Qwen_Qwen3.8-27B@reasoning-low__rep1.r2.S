.globl histogram
.text
.type histogram, @function
.size histogram, . - histogram

histogram:
    # %rdi = n, %rsi = data, %rdx = nbins, %rcx = hist
    push    %rbx               # save callee-saved rbx

    movq    %rdi, %rbx         # rbx = n

    # Zero hist using rep stosq
    # rep stosq uses: %rdi=dest, %rax=value, %rcx=count
    push    %rcx               # save hist pointer
    movq    %rcx, %rdi         # %rdi = hist (destination)
    movq    %rdx, %rcx         # %rcx = nbins (count)
    xorq    %rax, %rax         # %rax = 0 (value to store)
    rep stosq
    pop     %rax               # %rax = hist (restore)

    # Counting loop
    # %rax = hist, %rbx = n (remaining), %rsi = data (current pointer)
.count_loop:
    movq    (%rsi), %rdi               # %rdi = data[i]
    movq    (%rax, %rdi, 8), %rcx      # %rcx = hist[data[i]]
    incq    %rcx
    movq    %rcx, (%rax, %rdi, 8)      # hist[data[i]] = %rcx
    addq    $8, %rsi
    decq    %rbx
    jnz     .count_loop

    pop     %rbx               # restore rbx
    ret
