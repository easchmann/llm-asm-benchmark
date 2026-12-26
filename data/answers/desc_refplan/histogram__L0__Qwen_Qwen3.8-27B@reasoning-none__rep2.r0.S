    .text
    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # Step 1: Clear hist array
    # Loop over nbins elements, storing 0
    xor     rax, rax            # rax = 0 (index)
    test    rdx, rdx            # check if nbins == 0
    je      .Lskip_clear        # if nbins <= 0, skip (though nbins >= 1 per spec)

.Lclear_loop:
    mov     QWORD PTR [rcx + rax*8], 0
    inc     rax
    cmp     rax, rdx
    jne     .Lclear_loop
.Lskip_clear:

    # Step 2: Count
    # Loop over n elements of data
    xor     rax, rax            # rax = 0 (index)
    test    rdi, rdi            # check if n == 0
    je      .Lreturn            # if n <= 0, skip (though n >= 1 per spec)

.Lcount_loop:
    mov     r8, QWORD PTR [rsi + rax*8]   # r8 = data[i]
    inc     QWORD PTR [rcx + r8*8]         # hist[data[i]]++
    inc     rax
    cmp     rax, rdi
    jne     .Lcount_loop

.Lreturn:
    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
