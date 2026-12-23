    .text
    .globl histogram
histogram:
    # Zero the hist array: hist[0..nbins-1] = 0
    cld
    xorl %eax, %eax
    mov %rdi, %r8           # save n in r8
    mov %rcx, %r9           # save hist pointer in r9
    mov %rcx, %rdi          # rdi = hist (destination)
    mov %rdx, %rcx          # rcx = nbins (count)
    rep stosq               # write zeros

    # Loop over data: for i = 0..n-1: hist[data[i]]++
    test %r8, %r8
    jz .done
.loop:
    mov (%rsi), %rax        # rax = data[i]
    incq (%r9, %rax, 8)     # hist[data[i]]++
    add $8, %rsi            # advance to next data element
    dec %r8
    jnz .loop
.done:
    ret
