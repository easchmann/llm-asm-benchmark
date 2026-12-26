# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: n=%rdi, data=%rsi, nbins=%rdx, hist=%rcx
    .text
    .globl histogram
histogram:
    # Zero the histogram: hist[b] = 0 for b in [0, nbins)
    xor %r9d, %r9d              # r9 = 0 (zero constant for stores)
    xor %eax, %eax              # b = 0
.Lzero_loop:
    cmp %rdx, %rax
    jge .Lzero_done             # while b < nbins
    mov %r9, (%rcx,%rax,8)      # hist[b] = 0
    inc %rax
    jmp .Lzero_loop
.Lzero_done:

    # Count: for each data[i], increment hist[data[i]]
    xor %eax, %eax              # i = 0
.Lcount_loop:
    cmp %rdi, %rax
    jge .Ldone                  # while i < n
    mov (%rsi,%rax,8), %r8      # v = data[i]
    incq (%rcx,%r8,8)           # hist[v]++
    inc %rax
    jmp .Lcount_loop
.Ldone:
    ret
