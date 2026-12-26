# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

.globl histogram
.type histogram, @function

histogram:
    # Zero out hist array: rdx elements, 8 bytes each
    xor     %rax, %rax
    mov     %rdx, %r8
    test    %r8, %r8
    jz      .Lzero_done

.Lzero_loop:
    movq    $0, (%rcx,%rax,8)
    inc     %rax
    cmp     %r8, %rax
    jl      .Lzero_loop

.Lzero_done:
    # main loop
    xor     %r9, %r9          # i = 0
    test    %rdi, %rdi
    jz      .Ldone

.Lmain_loop:
    mov     (%rsi,%r9,8), %rax   # rax = data[i]
    incq    (%rcx,%rax,8)        # hist[data[i]]++
    inc     %r9
    cmp     %rdi, %r9
    jl      .Lmain_loop

.Ldone:
    ret

.size histogram, .-histogram
