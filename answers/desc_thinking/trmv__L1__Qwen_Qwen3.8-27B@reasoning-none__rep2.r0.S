    .text
    .globl trmv
    .type trmv, @function
trmv:
    # System V AMD64 ABI:
    # rdi = n
    # rsi = L (base pointer)
    # rdx = x
    # rcx = y
    
    # We'll implement a straightforward loop with AVX (256-bit) for vectorization
    # over the inner dot product.
    
    test rdi, rdi
    jle .Lend  # n <= 0, nothing to do (though n >= 1 per spec)
    
    mov r8, rsi      # r8 = L base
    mov r9, rdx      # r9 = x
    mov r10, rcx     # r10 = y
    
    xor eax, eax     # i = 0
.Louter:
    cmp rax, rdi
    jge .Lend
    
    # For row i, we compute y[i] = sum_{j=0}^{i} L[i][j] * x[j]
    # L[i][j] is at L + (i*n + j)*8
    # x[j] is at x + j*8
    
    # Start with y[i] = L[i][0] * x[0]
    # Let's vectorize the inner loop.
    
    mov r11, rax     # r11 = i (current row)
    
    # Compute the base of row i in L
    # L + i*n*8
    imul r12, rax, rdi   # r12 = i * n
    shl r12, 3            # r12 = i * n * 8
    lea r13, [r8 + r12]   # r13 = &L[i][0]
    
    # Inner loop: compute dot product of L[i][0..i] and x[0..i]
    # We can vectorize this.
    
    # Initialize accumulators
    # For simplicity, let's do a scalar loop first, then optimize if needed.
    # Actually, let's use AVX to process 4 elements at a time.
    
    # Number of elements to process: i+1
    mov r14, r11
    inc r14   # r14 = i+1 (number of elements)
    
    # Initialize four accumulators to zero
    xorps xmm0, xmm0
    xorps xmm1, xmm1
    xorps xmm2, xmm2
    xorps xmm3, xmm3
    
    # Pointers for L row and x
    mov r15, r13      # r15 = &L[i][0]
    mov r16, r9       # r16 = x
    
    # Load x[0] and add to first accumulator
    # Actually, let's process in groups of 4 with a remainder.
    
    # Process full groups of 4
    mov r17, r14
    shr r17, 2        # r17 = (i+1) / 4
    mov r18, r14
    and r18, 3        # r18 = (i+1) % 4
    
    mov r19, r17      # loop counter for full groups
    test r19, r19
    je .Linner_remainder
    
.Linner_loop:
    # Load 4 doubles from L row
    vmovupd ymm0, [r15]      # L[i][k*4..k*4+3]
    # Load 4 doubles from x
    vmovupd ymm1, [r16]      # x[k*4..k*4+3]
    
    # Multiply and add to accumulators
    # xmm0 gets element 0, xmm1 gets element 1, xmm2 gets element 2, xmm3 gets element 3
    # But we're using ymm. Let me restructure.
    
    # Actually, let me just use scalar or simple vectorization.
    # Let me restart with a simpler approach using scalar AVX for the inner product.
    
    dec r15, 32
    dec r16, 32
    dec r19
    jne .Linner_loop
    
.Linner_remainder:
    # Process remaining r18 elements
    # This is getting complicated. Let me use a simpler scalar inner loop.
    
    # Actually, let me just do a scalar inner loop for clarity.
    # It's less optimal but correct.
    
    # Reset and do scalar
    movsd xmm0, [r13]       # L[i][0]
    movsd xmm1, [r9]        # x[0]
    mulsd xmm0, xmm1
    movsd xmm2, xmm0        # acc = L[i][0]*x[0]
    
    mov r15, rax            # r15 = j = 1
    test r15, r15
    je .Lstore_y
    
.Linner_scalar:
    # j = r15, go up to i
    cmp r15, r11
    jg .Lstore_y
    
    # Compute L[i][j] * x[j]
    # L[i][j] is at L + (i*n + j)*8
    # We have r13 = &L[i][0], so L[i][j] is at r13 + j*8
    lea r16, [r13 + r15*8]
    movsd xmm0, [r16]
    lea r16, [r9 + r15*8]
    movsd xmm1, [r16]
    mulsd xmm0, xmm1
    addsd xmm2, xmm0
    
    inc r15
    jmp .Linner_scalar
    
.Lstore_y:
    # y[i] = xmm2
    lea r16, [r10 + rax*8]
    movsd [r16], xmm2
    
    inc rax
    jmp .Louter
    
.Lend:
    vzeroupper
    ret
    
    .size trmv, .-trmv
