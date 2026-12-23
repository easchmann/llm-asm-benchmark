    .text
    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # Step 1: Clear hist array
    # Loop over nbins elements, storing 0
    xorq    %rax, %rax            # rax = 0 (index)
    testq   %rdx, %rdx            # check if nbins == 0
    je      .Lskip_clear        # if nbins <= 0, skip (though nbins >= 1 per spec)

.Lclear_loop:
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdx, %rax
    jne     .Lclear_loop
.Lskip_clear:

    # Step 2: Count
    # Loop over n elements of data
    xorq    %rax, %rax            # rax = 0 (index)
    testq   %rdi, %rdi            # check if n == 0
    je      .Lreturn            # if n <= 0, skip (though n >= 1 per spec)

.Lcount_loop:
    movq    (%rsi,%rax,8), %r8   # r8 = data[i]
    incl    (%rcx,%r8,8)         # hist[data[i]]++
    incq    %rax
    cmpq    %rdi, %rax
    jne     .Lcount_loop

.Lreturn:
    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
