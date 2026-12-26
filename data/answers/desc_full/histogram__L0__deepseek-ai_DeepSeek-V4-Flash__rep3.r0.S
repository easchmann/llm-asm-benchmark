.globl histogram
.text

histogram:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp          # align stack (optional, we don't need it)

    # Zero out hist array
    xor     %eax, %eax
    xor     %r8d, %r8d        # r8 = 0 (loop index)
zero_loop:
    cmp     %rdx, %r8
    jge     zero_done
    movq    $0, (%rcx,%r8,8)
    inc     %r8
    jmp     zero_loop
zero_done:

    # Main loop over data
    xor     %r9, %r9          # i = 0
data_loop:
    cmp     %rdi, %r9
    jge     done
    
    # Load data[i]
    movq    (%rsi,%r9,8), %r10   # r10 = data[i]
    # Increment hist[data[i]]
    incq    (%rcx,%r10,8)
    
    inc     %r9
    jmp     data_loop

done:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size histogram, .-histogram
