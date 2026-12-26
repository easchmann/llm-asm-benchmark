.globl histogram
.text

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

histogram:
    # prologue
    push %rbp
    mov %rsp, %rbp
    
    # zero out hist
    xor %eax, %eax
    mov %rdx, %r8               # r8 = nbins
    mov %rcx, %r9               # r9 = hist pointer
    mov %r8, %rcx               # rcx = nbins (for rep stos)
    mov %r9, %rdi               # rdi = hist
    rep stosq                   # zero nbins * 8 bytes
    
    # set up loop counters
    mov %rdi, %r9               # save hist pointer (now after zeroing)
    sub %r8, %r9                # r9 = original hist pointer
    mov %rsi, %r10              # r10 = data pointer
    mov %rdi, %r11              # r11 = hist pointer (current)
    mov %rdi, %rax              # backup hist pointer (after zeroing)
    mov %r10, %rsi              # rsi = data pointer
    
    # main loop
    test %rdi, %rdi
    jz .Ldone
    
    mov %rdi, %rcx              # rcx = n (original value)
    mov %rsi, %r12              # r12 = data pointer
    mov %rax, %r13              # r13 = hist pointer
    
.Lloop:
    mov (%r12), %r14            # r14 = data[i]
    lea (%r13,%r14,8), %r15     # r15 = &hist[data[i]]
    incq (%r15)                 # hist[data[i]]++
    add $8, %r12                # advance data pointer
    dec %rcx
    jnz .Lloop
    
.Ldone:
    # epilogue
    leave
    ret
