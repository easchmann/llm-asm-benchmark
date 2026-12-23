.text
.globl trmv
.type trmv, @function

trmv:
    # Arguments (System V AMD64):
    #   %rdi = n
    #   %rsi = L
    #   %rdx = x
    #   %rcx = y

    # n is in %rdi
    # We need to compute y[i] = sum_{j=0}^{i} L[i][j] * x[j]
    # for each i from 0 to n-1.

    # Use loop over rows i.
    # For each row i, compute dot product of L[i][0..i] with x[0..i].

    # Registers:
    #   %r8 = current row index i
    #   %rax = pointer to current row in L
    #   %rcx = y (output pointer) - but we need to preserve? Let's use %r9 for y base
    #   Actually, let's set up:
    #   %r8 = i (loop counter)
    #   %r9 = y base pointer
    #   %rax = L base pointer (or just use %rsi directly)
    #   %rdx = x base pointer

    # Save n in a register we'll use
    movq    %rdi, %r10      # n in %r10
    movq    %rcx, %r9       # y base in %r9

    # %r8 = i = 0
    xorq    %r8, %r8

.loop_start:
    # For row i (%r8), compute y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
    
    # Start with y[i] = 0.0
    xorpd   %xmm0, %xmm0    # xmm0 = 0.0 (accumulator for the dot product)
    
    # j = 0
    xorq    %r11, %r11      # j in %r11
    
    # For this row, compute dot product
    .dot_loop:
        # L[i][j] is at L + i*n + j
        # We have L base in %rsi, i in %r8, j in %r11
        # Compute address: %rsi + i*n + j
        # i*n: we need to compute %r8 * %r10 (n)
        
        # But doing multiply each iteration is expensive. 
        # Alternative: increment pointer to L[i][j] by 8 each iteration.
        # For row i, the start of row is at L + i*n
        # Let's compute the starting address of row i first.
        
        # Actually, let me restructure: compute row start once per row.
        # Let me redo the loop structure.

        # Actually, let me just compute the address each time since n is variable.
        # i * n = %r8 * %r10
        # Address = %rsi + i*n + j*8
        
        # Multiply %r8 * %r10
        # Use mulq? No, let's use imul or just shift if possible. Since n is arbitrary, use mul.
        
        # Actually, for simplicity and clarity, let me restructure:
        # Precompute row start for row i.
        
        # Let me restart the inner loop approach:
        # For row i:
        #   row_start = L + i * n
        #   For j = 0 to i:
        #       acc += L[row_start + j] * x[j]
        
        # I'll compute row_start before the inner loop.
        # But I'm already inside the inner loop. Let me restructure.

        # Break out and restructure. For now, let me just compute inline.
        
        # Compute i * n
        movq    %r8, %rax
        mulq    %r10          # %rax = %rdx = i * n (high part ignored, n fits in 64 bits, i < n, so product < n^2, fits in 64 bits for reasonable n)
        # Actually, %rdx:%rax = %rax * %r10. For reasonable n, %rdx will be 0.
        
        # Address of L[i][j] = %rsi + %rax + j*8
        # j*8 = %r11 * 8
        # Address = %rsi + %rax + %r11*8
        
        # Load L[i][j]
        # Effective address: %rsi + %rax + %r11*8
        # We can use SIB byte: %rsi + %rax + 8*%r11
        # But x86 addressing: base + index*scale + disp
        # base = %rsi, index = %rax (scale 1), but we also need + 8*%r11
        # This doesn't fit in one addressing mode since we need two indices.
        
        # Let me compute the offset: offset = i*n + j
        # offset = %rax + %r11
        # Then address = %rsi + offset*8
        
        addq    %r11, %rax    # %rax = i*n + j
        
        # Address = %rsi + %rax * 8
        # = %rsi + %rax shifted left 3
        # Use: movsd (%rsi,%rax,8), %xmm1
        movsd   8*1(%rsi,%rax,8), %xmm1   # Hmm, no. %rsi + %rax*8
        # Wait: (%rsi,%rax,8) gives %rsi + 8*%rax. That's correct.
        movsd   (%rsi,%rax,8), %xmm1
        
        # Load x[j] = x + j*8
        movsd   (%rdx,%r11,8), %xmm2
        
        # Multiply and add to accumulator
        # acc += L[i][j] * x[j]
        # Use mulpd or mulpd? No, these are single doubles.
        # Use: mulsd %xmm2, %xmm1 -> xmm1 = L[i][j] * x[j]
        mulsd   %xmm2, %xmm1
        
        # acc += xmm1
        # acc is in %xmm0. Use addsd.
        addsd   %xmm1, %xmm0
        
        # Increment j
        incq    %r11
        
        # Check if j <= i
        cmpq    %r8, %r11
        jle     .dot_loop
    
    # Store y[i] = accumulator
    # y[i] is at y + i*8
    movsd   %xmm0, (%r9,%r8,8)
    
    # Increment i
    incq    %r8
    
    # Check if i < n
    cmpq    %r10, %r8
    jl      .loop_start
    
    ret

.size trmv, .-trmv
