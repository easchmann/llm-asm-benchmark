.text
.globl trmv
.type trmv, @function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # Save n in r12
    mov r12, rdi
    xor r8, r8              # r8 = i (row index)
    lea r10, [rsi + rdi*8]  # r10 = pointer to next row in L (stride = 8*n)
                            # Actually we need: rsi advances by 8*n each row
                            # Let's compute stride: we'll use r9 for stride? 
                            # Better: keep rsi as current row start, advance by 8*n

    # r12 = n
    # rsi = L (current row pointer)
    # rdx = x
    # rcx = y
    # r8 = i

    cmp r12, 1
    jb .done                 # n >= 1 always per spec, but just in case

    # We'll use:
    # r8 = i (row index)
    # rsi = pointer to L[i][0]
    # rdx = x
    # rcx = y (we'll advance it each row)
    # r12 = n
    # For each row, we compute dot product of first (i+1) elements

    # Precompute: we need to advance rsi by 8*n each row.
    # Let's use r9 to hold the byte stride: 8*n
    # But r9 is used in loops. Let me use r13 for the stride.
    
    lea r13, [rdi*8]        # r13 = 8*n (byte offset to next row)
    
.row_loop:
    # i = r8
    # We need sum_{j=0}^{i} L[i][j] * x[j]
    
    # Compute i+1
    lea r9, [r8 + 1]        # r9 = i+1 = number of elements to process
    
    # Vector part: process 4 at a time
    # r11 = largest multiple of 4 <= r9
    mov r11, r9
    and r11, -4             # r11 = r9 & ~3
    
    # Clear accumulator
    vpxor ymm0, ymm0, ymm0
    
    # Set up pointers for vector loop
    # rsi = L[i][0]
    # rdx = x[0]
    # We need a temporary pointer for L row, since we'll modify it
    mov r14, rsi            # r14 = pointer to L[i][0]
    mov r15, rdx            # r15 = pointer to x[0]
    
    # Vector loop: j from 0 to r11-1, step 4
    # r9 is reused as counter? No, let's use r10 as loop counter for vector part
    # Actually, let's just loop while r11 > 0, decrementing by 4
    
    mov r10, r11            # r10 = number of elements to process in vector (multiple of 4)
    
    test r10, r10
    jz .vec_done
    
.vec_loop:
    # Load L[i][j..j+3]
    vmovupd ymm1, [r14]
    # Load x[j..j+3]
    vmulupd ymm1, ymm1, [r15]
    # Add to accumulator
    vaddpd ymm0, ymm0, ymm1
    
    # Advance pointers by 4 doubles = 32 bytes
    add r14, 32
    add r15, 32
    sub r10, 4
    
    test r10, r10
    jnz .vec_loop
    
.vec_done:
    # Now reduce ymm0 to a scalar
    # ymm0 = [a, b, c, d] (4 double lanes)
    
    # Extract low 128 bits
    vmovdqu xmm1, ymm0
    
    # Extract high 128 bits
    vextractf128 xmm2, ymm0, 1
    
    # Add: [a+c, b+d]
    addpd xmm1, xmm2
    
    # Now horizontal add of the two doubles in xmm1
    # Use shufps to swap the two 64-bit halves (works on 128-bit)
    # shufps xmm2, xmm1, 0x1 gives [xmm1[1], xmm1[0], xmm1[3], xmm1[2]]
    # But we only care about the low 64 bits after add
    movaps xmm2, xmm1
    shufps xmm2, xmm2, 0x1    # xmm2 = [b+d, a+c, b+d, a+c] (as singles)
                               # But as doubles: low double = b+d, high double = a+c
    addpd xmm1, xmm2           # xmm1 = [a+c+b+d, ...]
    
    # Now scalar tail: j from r11 to i
    # r11 is the number of elements processed by vector
    # We need to process r9 - r11 elements (which is 0, 1, 2, or 3)
    
    # Pointers to L[i][r11] and x[r11]
    lea r14, [rsi + r11*8]    # r14 = &L[i][r11]
    lea r15, [rdx + r11*8]    # r15 = &x[r11]
    
    # Number of scalar elements to process
    lea r10, [r9 - r11]       # r10 = number of scalar elements (0 to 3)
    
    # Accumulator: use xmm1 which has the vector sum in low double
    # We'll add scalar products to it
    
    test r10, r10
    jz .store_y
    
.scalar_loop:
    # Load L[i][j]
    movsd xmm2, [r14]
    # Load x[j]
    mulsd xmm2, [r15]
    # Add to accumulator
    addsd xmm1, xmm2
    
    # Advance
    add r14, 8
    add r15, 8
    dec r10
    
    test r10, r10
    jnz .scalar_loop
    
.store_y:
    # Store result to y[i]
    movsd [rcx], xmm1
    
    # Advance to next row
    inc r8
    add rcx, 8                # y[i+1]
    add rsi, r13              # L[i+1][0], advance by 8*n
    
    # Check if we're done
    cmp r8, r12
    jb .row_loop

.done:
    vzeroupper
    ret

.size trmv, .-trmv
