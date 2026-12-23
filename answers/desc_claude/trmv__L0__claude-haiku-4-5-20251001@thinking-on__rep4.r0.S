.text
.globl trmv
.type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    
    test    %rdi, %rdi
    jle     .Ldone
    
    xor     %r8, %r8        # i = 0
    
.Louter:
    cmp     %rdi, %r8
    jge     .Ldone
    
    # Compute byte offset for row i: (i*n)*8
    mov     %r8, %r10
    imul    %rdi, %r10      # r10 = i*n
    shl     $3, %r10        # r10 = (i*n)*8
    
    pxor    %xmm0, %xmm0    # accumulator for y[i]
    xor     %r9, %r9        # j = 0
    lea     (%rsi,%r10,1), %r11  # r11 points to L[i*n]
    
.Linner:
    cmp     %r8, %r9        # if (j > i)
    jg      .Linner_done
    
    movsd   (%r11,%r9,8), %xmm1   # L[i*n + j]
    movsd   (%rdx,%r9,8), %xmm2   # x[j]
    mulsd   %xmm2, %xmm1          # L[i*n + j] * x[j]
    addsd   %xmm1, %xmm0          # accumulate
    
    inc     %r9
    jmp     .Linner
    
.Linner_done:
    movsd   %xmm0, (%rcx,%r8,8)   # y[i] = accumulator
    inc     %r8
    jmp     .Louter
    
.Ldone:
    ret
