.globl trmv

trmv:
    # Arguments:
    # rdi = n (number of rows/columns)
    # rsi = L (pointer to matrix)
    # rdx = x (pointer to vector)
    # rcx = y (pointer to output vector)
    
    # Handle n <= 0
    test    %rdi, %rdi
    jle     .Lreturn
    
    # Initialize outer loop: i = 0
    xor     %r8, %r8            # r8 = i
    
.Louter_loop:
    cmp     %r8, %rdi           # while i < n
    jle     .Lreturn
    
    # Initialize y[i] = 0.0
    xorpd   %xmm0, %xmm0        # xmm0 = 0.0
    
    # Compute offset to L[i*n + 0]
    mov     %r8, %r9            # r9 = i
    imul    %rdi, %r9           # r9 = i * n
    lea     (%rsi, %r9, 8), %r10 # r10 = &L[i*n]
    
    # Initialize inner loop: j = 0
    xor     %r11, %r11          # r11 = j
    
.Linner_loop:
    cmp     %r11, %r8           # while j <= i
    jl      .Linner_loop_end
    
    # Load L[i*n + j]
    movsd   (%r10, %r11, 8), %xmm1
    
    # Load x[j]
    movsd   (%rdx, %r11, 8), %xmm2
    
    # Multiply and accumulate
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    # j++
    inc     %r11
    jmp     .Linner_loop
    
.Linner_loop_end:
    # Store y[i] = xmm0
    movsd   %xmm0, (%rcx, %r8, 8)
    
    # i++
    inc     %r8
    jmp     .Louter_loop
    
.Lreturn:
    ret
