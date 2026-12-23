.globl trmv
trmv:
    # rdi = n
    # rsi = L
    # rdx = x
    # rcx = y
    
    xor %r8, %r8        # i = 0
    
.Louter_loop:
    cmp %r8, %rdi       # if (i >= n) exit
    jle .Lend
    
    # Compute &L[i*n] - address of start of row i
    mov %r8, %r10
    imul %rdi, %r10     # r10 = i*n
    lea (%rsi, %r10, 8), %r11  # r11 = &L[i][0]
    
    xorpd %xmm0, %xmm0  # sum = 0.0
    xor %r9, %r9        # j = 0
    
.Linner_loop:
    cmp %r9, %r8        # if (j > i) exit inner loop
    jl .Linner_end
    
    # Load L[i][j] and x[j], multiply and accumulate
    movsd (%r11, %r9, 8), %xmm1   # xmm1 = L[i][j]
    mulsd (%rdx, %r9, 8), %xmm1   # xmm1 *= x[j]
    addsd %xmm1, %xmm0             # sum += xmm1
    
    inc %r9
    jmp .Linner_loop
    
.Linner_end:
    movsd %xmm0, (%rcx, %r8, 8)  # y[i] = sum
    
    inc %r8
    jmp .Louter_loop
    
.Lend:
    ret
