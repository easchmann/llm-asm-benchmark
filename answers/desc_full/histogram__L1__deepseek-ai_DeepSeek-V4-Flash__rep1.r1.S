.globl histogram
.text

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

histogram:
    # save original n and pointers
    push %rbp
    mov %rsp, %rbp
    
    # save n and data pointer
    mov %rdi, %r8        # r8 = n
    mov %rsi, %r9        # r9 = data
    
    # zero out hist: use rep stosq
    mov %rcx, %rdi       # rdi = hist pointer
    mov %rdx, %rcx       # rcx = nbins
    xor %eax, %eax
    rep stosq            # zero all nbins longs
    
    # now rdi = hist + nbins*8, but we need original hist pointer
    # compute hist base: rdi - nbins*8
    mov %rdx, %r10       # r10 = nbins
    shl $3, %r10         # r10 = nbins*8
    sub %r10, %rdi       # rdi = original hist pointer (base)
    
    # loop over data
    mov %r8, %r11        # r11 = n (loop counter)
    mov %r9, %r12        # r12 = data pointer
    mov %rdi, %r13       # r13 = hist base pointer
    
    test %r11, %r11
    jz .Ldone
    
.Lloop:
    mov (%r12), %rax     # rax = data[i]
    incq (%r13,%rax,8)   # hist[data[i]]++
    add $8, %r12         # advance data pointer
    dec %r11
    jnz .Lloop
    
.Ldone:
    leave
    ret
