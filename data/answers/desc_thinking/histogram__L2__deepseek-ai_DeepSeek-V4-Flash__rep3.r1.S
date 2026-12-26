.globl histogram
.text

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

histogram:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Zero out hist array
    xor %eax, %eax
    mov %rdx, %r8          # nbins
    mov %rcx, %r9          # hist

    test %r8, %r8
    jle .Lskip_clear

    # Zero in 8-byte stores
    xor %r10d, %r10d
.Lclear:
    movq $0, (%r9,%r10,8)
    inc %r10
    cmp %r8, %r10
    jl .Lclear

.Lskip_clear:

    # Process data
    mov %rdi, %r11         # n
    test %r11, %r11
    jle .Ldone

    xor %r12d, %r12d       # i = 0
.Lloop:
    mov (%rsi,%r12,8), %rbx   # data[i]
    incq (%rcx,%rbx,8)        # hist[data[i]]++
    inc %r12
    cmp %r11, %r12
    jl .Lloop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size histogram, .-histogram
