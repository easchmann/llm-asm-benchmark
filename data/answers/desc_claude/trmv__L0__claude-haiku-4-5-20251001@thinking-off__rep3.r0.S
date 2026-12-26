.globl trmv
.text
trmv:
    # Arguments:
    # rdi = n
    # rsi = L (pointer to matrix)
    # rdx = x (pointer to vector)
    # rcx = y (pointer to output vector)
    
    # Handle edge case: n <= 0
    cmp $0, %rdi
    jle .Ldone
    
    # rdi = n, rsi = L, rdx = x, rcx = y
    xor %r8, %r8            # i = 0
    
.Louter_loop:
    # i = r8
    cmp %r8, %rdi
    jle .Ldone
    
    # Calculate offset for row i: i * n
    mov %r8, %r9
    imul %rdi, %r9          # r9 = i * n
    
    # Initialize sum to 0.0
    xorpd %xmm0, %xmm0      # sum = 0.0
    
    xor %r10, %r10          # j = 0
    
.Linner_loop:
    # j = r10, i = r8
    cmp %r10, %r8
    jl .Linner_done
    
    # Calculate L[i*n + j]
    mov %r9, %r11
    add %r10, %r11          # r11 = i*n + j
    
    # Load L[i*n + j]
    movsd (%rsi, %r11, 8), %xmm1
    
    # Load x[j]
    movsd (%rdx, %r10, 8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    # j++
    inc %r10
    jmp .Linner_loop
    
.Linner_done:
    # Store y[i] = sum
    movsd %xmm0, (%rcx, %r8, 8)
    
    # i++
    inc %r8
    jmp .Louter_loop
    
.Ldone:
    ret
