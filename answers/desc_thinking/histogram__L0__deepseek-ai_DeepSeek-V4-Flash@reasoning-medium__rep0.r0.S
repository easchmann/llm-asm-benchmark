.text
.globl histogram
histogram:
    # Save arguments in caller-saved registers.
    mov %rdi, %r8          # r8 = n
    mov %rsi, %r9          # r9 = data
    mov %rcx, %r11         # r11 = hist

    # Zero out hist[0..nbins-1]
    xor %eax, %eax         # rax = 0
    mov %r11, %rdi         # rdi = hist
    mov %rdx, %rcx         # rcx = nbins
    rep stosq              # while (rcx--) *rdi++ = 0

    # Fill histogram
    mov %r8, %rdx          # rdx = n
    xor %ecx, %ecx         # i = 0 (also zeros rcx)
.Lloop:
    mov (%r9,%rcx,8), %rax # rax = data[i]
    incq (%r11,%rax,8)     # hist[rax]++
    inc %rcx               # i++
    cmp %rdx, %rcx
    jl .Lloop

    ret
.size histogram, .-histogram
