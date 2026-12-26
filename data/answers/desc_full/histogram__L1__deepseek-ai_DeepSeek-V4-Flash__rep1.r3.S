.globl histogram
.text

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

histogram:
    # Save callee-saved registers and original arguments
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rdi          # save n
    push %rsi          # save data
    push %rdx          # save nbins
    push %rcx          # save hist

    # Zero hist: rep stosq
    mov %rcx, %rdi     # rdi = hist
    mov %rdx, %rcx     # rcx = nbins
    xor %eax, %eax
    rep stosq          # zero hist[0..nbins-1]

    # Restore original arguments
    pop %rcx           # rcx = hist
    pop %rdx           # rdx = nbins
    pop %rsi           # rsi = data
    pop %rdi           # rdi = n

    # Setup loop
    mov %rsi, %r12     # r12 = data pointer
    mov %rcx, %rbx     # rbx = hist base
    mov %rdi, %r13     # r13 = n counter

.Lloop:
    test %r13, %r13
    jz .Ldone

    mov (%r12), %rax   # load data[i]
    incq (%rbx,%rax,8) # hist[data[i]]++
    add $8, %r12
    dec %r13
    jmp .Lloop

.Ldone:
    # Pop callee-saved registers (in reverse order)
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
