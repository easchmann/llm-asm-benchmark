.globl histogram
.text

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

histogram:
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Zero hist: rep stosq
    mov %rcx, %r15       # r15 = hist (save)
    mov %rdx, %r14       # r14 = nbins (save)
    mov %r15, %rdi       # rdi = hist
    mov %r14, %rcx       # rcx = nbins
    xor %eax, %eax
    rep stosq            # zero hist[0..nbins-1]
    
    # Setup loop
    mov %rdi, %r13       # r13 = n (original rdi)
    mov %rsi, %r12       # r12 = data pointer
    mov %r15, %rbx       # rbx = hist base (since rdi changed)
    
.Lloop:
    test %r13, %r13
    jz .Ldone
    
    mov (%r12), %rax     # load data[i]
    incq (%rbx,%rax,8)   # hist[data[i]]++
    add $8, %r12
    dec %r13
    jmp .Lloop
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
