    .text
    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # Step 1: Clear hist array (nbins 8-byte elements)
    movq    $0, %rax              # rax = 0 (bin index)
    testq   %rdx, %rdx
    je      .Lcount               # if nbins == 0, skip (though spec says >= 1)

.Lclear:
    movq    $0, 8*(%rcx, %rax, 1)
    incq    %rax
    cmpq    %rdx, %rax
    jne     .Lclear

.Lcount:
    # Step 2: Count occurrences
    movq    $0, %rax              # rax = 0 (data index)
    testq   %rdi, %rdi
    je      .Lret                 # if n == 0, skip (though spec says >= 1)

.Lloop:
    movq    8*(%rsi, %rax, 1), %r8    # r8 = data[i]
    incq    8*(%rcx, %r8, 1)          # hist[data[i]]++
    incq    %rax
    cmpq    %rdi, %rax
    jne     .Lloop

.Lret:
    ret
    .size histogram, .-histogram
