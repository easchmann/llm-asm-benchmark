    .text
    .globl histogram

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
    # Save n and hist base (rsi= data is preserved across rep stosq)
    mov %rdi, %r8        # r8 = n
    mov %rcx, %r9        # r9 = hist base

    # Zero out hist[0..nbins-1]
    xor %eax, %eax       # value to store = 0
    mov %rcx, %rdi       # destination = hist
    mov %rdx, %rcx       # count = nbins
    rep stosq            # zero nbins 64-bit slots

    # Restore arguments for counting loop
    mov %r8, %rdi        # rdi = n
    mov %r9, %rcx        # rcx = hist base
    # rsi already points to data

    test %rdi, %rdi
    jz  .Ldone

.Lloop:
    mov (%rsi), %rax     # rax = data[i]
    incq (%rcx,%rax,8)   # hist[data[i]]++
    add $8, %rsi         # advance data pointer
    dec %rdi
    jnz .Lloop

.Ldone:
    ret
