.text
.globl histogram
.type histogram, @function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    testq   %rdi, %rdi
    jle     .Ldone

    # zero hist[0..nbins-1]
    movq    %rcx, %r8          # r8 = hist base
    movq    %rdx, %r9          # r9 = nbins
    xorq    %rax, %rax         # rax = index for zeroing
.Lzero_loop:
    cmpq    %r9, %rax
    jge     .Lzero_done
    movq    $0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lzero_loop
.Lzero_done:

    xorq    %rax, %rax         # rax = loop index into data
.Lcount_loop:
    cmpq    %rdi, %rax
    jge     .Ldone
    movq    (%rsi,%rax,8), %r10   # r10 = data[i]
    incq    (%rcx,%r10,8)
    incq    %rax
    jmp     .Lcount_loop

.Ldone:
    ret

.size histogram, .-histogram
