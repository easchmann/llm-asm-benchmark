    .text
    .globl syrk
    .type syrk, @function
syrk:
    # Arguments:
    # %rdi = n
    # %rsi = m
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rdx = C (double*)
    # %rcx = A (const double*)
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    pushq %r8
    pushq %r9
    pushq %r10
    pushq %r11
    
    movq %rdi, %r12   # n
    movq %rsi, %r13   # m
    movsd %xmm0, -8(%rsp)  # save alpha
    movsd %xmm1, -16(%rsp) # save beta
    movq %rdx, %r14  # C
    movq %rcx, %r15  # A
    
    # Outer loop: for i = 0 to n-1
    movq $0, %rbx
    cmpq %rbx, %r12
    je .done
    
.outer_loop:
    # i = %rbx
    # Compute C[i][j] for j = 0 to i
    # A[i] is at A + i*m
    # We need to compute: for each j from 0 to i:
    #   C[i][j] = beta * C[i][j] + alpha * dot(A[i], A[j])
    
    # Let's compute the dot products for all j in 0..i in a loop
    # For efficiency, we can compute each dot product separately
    
    movq %rbx, %r8  # j counter
    cmpq %rbx, %r8
    je .row_done
    
    # For each j from 0 to i, compute dot product and update C[i][j]
    movq $0, %r8    # j = 0
    
.j_loop:
    # j = %r8
    # Compute dot product of A[i] and A[j]
    # A[i] is at A + i*m, A[j] is at A + j*m
    # Sum over k=0 to m-1 of A[i*m+k] * A[j*m+k]
    
    # Set up pointers
    leaq (%r15, %rbx, 8), %rax   # A + i*m (but wait, m is in bytes? No, m is count)
    # Actually: A[i][k] = A[i*m + k], so address = A + (i*m + k)*8
    # A[i] base = A + i*m*8
    movq %r13, %r9
    imulq %rbx, %r9
    leaq (%r15, %r9, 8), %rax   # ptr to A[i][0]
    
    movq %r13, %r9
    imulq %r8, %r9
    leaq (%r15, %r9, 8), %rcx   # ptr to A[j][0]
    
    # Now compute dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
    # Use AVX for this
    movapd %xmm0, %xmm6    # temporary, but let's use xmm7
    # Actually, let me use ymm registers for AVX
    
    # Initialize sum to 0
    xorpd %ymm0, %ymm0
    
    # Load alpha
    movapd -8(%rsp), %ymm7  # alpha in ymm7
    
    # Dot product loop
    # We can process 4 doubles at a time with AVX
    movq %r13, %rdx         # m
    shrq $2, %rdx           # m/4 iterations
    # Handle remainder
    
    # First, handle the main loop with AVX
    # Pointers: %rax = A[i], %rcx = A[j]
    
    # Let's do the dot product more carefully
    # Save m/4 and remainder
    movq %r13, %r9          # m
    movq %r9, %rdx
    andq $3, %r9            # remainder
    shrq $2, %rdx           # number of AVX iterations
    
    # AVX dot product loop
    testq %rdx, %rdx
    je .no_avx_iters
    
.avx_dot_loop:
    vmulpd (%rax), %ymm0, %ymm1    # ymm1 = A[i][0..3] * ... wait, we need A[i][k]*A[j][k]
    # Let me restructure:
    # ymm0 should accumulate the sum
    # Load A[i][k..k+3] and A[j][k..k+3], multiply, add to ymm0
    
    vzeroupper
    # Actually let me redo this with proper AVX usage
    
    # Let me restart the dot product computation more carefully
    xorpd %ymm0, %ymm0
    xorpd %ymm1, %ymm1
    xorpd %ymm2, %ymm2
    xorpd %ymm3, %ymm3
    
    # Reset pointers
    leaq (%r15, %r13, 8, %rbx), %rax   # A + i*m, but r13 is m... 
    # Wait, %r13 = m (the count). Let me use:
    # A[i] = A + i * m * 8
    # I need to compute i * m * 8
    movq %rbx, %r9
    imulq %r13, %r9
    shlq $3, %r9
    leaq (%r15, %r9), %rax
    
    movq %r8, %r9
    imulq %r13, %r9
    shlq $3, %r9
    leaq (%r15, %r9), %rcx
    
    # Now %rax points to A[i], %rcx points to A[j]
    
    # Get iteration count
    movq %r13, %rdx
    shrq $2, %rdx
    
    # AVX loop: 4 doubles per iteration
    vmovapd %ymm0, %ymm4  # save initial zero
    xorpd %ymm0, %ymm0
    
    testq %rdx, %rdx
    je .avx_dot_done
    
.avx_dot_loop2:
    vloadup2p (%rax), %ymm1    # or vmmovup
    # Let me use proper AVX instructions
    # vymm1 = A[i][0..3], vymm2 = A[j][0..3]
    # Need to load them
    
    # Actually, let me use simpler SSE2/AVX approach
    # For clarity, let me use scalar SSE2 with unrolling
    
    # Let me just do a simple scalar loop for the dot product
    # This will be slower but correct
    
    vzeroupper
    jmp .scalar_dot_product
    
.done_avx_dot:
    ret

    # Let me rewrite this more carefully with a clean approach
    # I'll use a straightforward scalar implementation with SSE2 for the dot products

syrk:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    pushq %r11
    
    movq %rdi, %r12   # n
    movq %rsi, %r13   # m
    movsd %xmm0, (%rsp)     # alpha
    movsd %xmm1, 8(%rsp)    # beta
    movq %rdx, %r14  # C
    movq %rcx, %r15  # A
    
    # Outer loop: i = 0 to n-1
    movq $0, %rbx
    
    testq %r12, %r12
    je .syrk_done
    
.outer:
    # i = %rbx
    # For j = 0 to i, update C[i][j]
    movq $0, %r10   # j
    
    cmplq %rbx, %r10
    je .next_i
    
.j_loop:
    # j = %r10
    # Compute dot = sum_{k=0}^{m-1} A[i*m+k] * A[j*m+k]
    
    # Pointers to A[i] and A[j]
    movq %rbx, %r11
    imulq %r13, %r11
    shlq $3, %r11
    leaq (%r15, %r11), %rax   # A[i]
    
    movq %r10, %r11
    imulq %r13, %r11
    shlq $3, %r11
    leaq (%r15, %r11), %rcx   # A[j]
    
    # Compute dot product
    xorpd %xmm0, %xmm0
    xorpd %xmm1, %xmm1
    movq %r13, %rdx
    
    testq %rdx, %rdx
    je .dot_done
    
.dot_loop:
    movapd (%rax), %xmm2
    mulpd (%rcx), %xmm2
    addpd %xmm2, %xmm0
    
    addq $8, %rax
    addq $8, %rcx
    decq %rdx
    jne .dot_loop
    
.dot_done:
    # Sum the two elements in xmm0
    movapd %xmm0, %xmm1
    shufpd $1, %xmm0, %xmm1  # swap lanes
    addpd %xmm0, %xmm1
    # xmm1 now has the sum, and we need the low element
    movlpd %xmm1, %xmm0     # move low double to xmm0
    # Actually, let me do this more carefully
    # After the loop, xmm0 has [sum_low, sum_high] where sum_low = sum of even-indexed products, sum_high = sum of odd-indexed
    # Wait no, with mulpd and addpd on xmm, we get pairwise operations
    
    # Let me redo the dot product properly with horizontal sum
    
    # Reload and redo
    xorpd %xmm0, %xmm0
    movq %r13, %rdx
    
    # Re-derive pointers
    movq %rbx, %r11
    imulq %r13, %r11
    shlq $3, %r11
    leaq (%r15, %r11), %rax
    
    movq %r10, %r11
    imulq %r13, %r11
    shlq $3, %r11
    leaq (%r15, %r11), %rcx
    
    testq %rdx, %rdx
    je .dot_done2
    
.dot_loop2:
    movapd (%rax), %xmm2
    mulpd (%rcx), %xmm2
    addpd %xmm2, %xmm0
    addq $8, %rax
    addq $8, %rcx
    decq %rdx
    jne .dot_loop2
    
.dot_done2:
    # Horizontal sum: xmm0 = [a, b], result = a + b
    movapd %xmm0, %xmm1
    shufpd $0x1, %xmm1, %xmm1   # xmm1 = [b, a]
    addpd %xmm0, %xmm1
    movlpd %xmm1, %xmm0     # xmm0 = a + b
    
    # Now compute: beta * C[i][j] + alpha * dot
    # C[i][j] is at C + (i*n + j) * 8
    movq %rbx, %r11
    imulq %r12, %r11       # i * n
    addq %r10, %r11        # i*n + j
    shlq $3, %r11          # * 8
    leaq (%r14, %r11), %rax   # &C[i][j]
    
    # Load C[i][j], multiply by beta
    movapd (%rsp), %xmm2     # alpha
    movapd 8(%rsp), %xmm3    # beta
    
    movsd (%rax), %xmm1      # C[i][j]
    mulsd (%rsp), %xmm1      # alpha * C[i][j]  -- wait, I want beta * C[i][j]
    # Let me fix: beta * C[i][j]
    movsd 8(%rsp), %xmm3     # beta
    mulsd (%rax), %xmm3      # beta * C[i][j]
    
    # alpha * dot
    mulsd (%rsp), %xmm0      # alpha * dot
    
    # Add
    addsd %xmm0, %xmm3       # beta*C[i][j] + alpha*dot
    
    # Store back
    movsd %xmm3, (%rax)
    
    incq %r10
    cmplq %rbx, %r10
    jne .j_loop
    
.next_i:
    incq %rbx
    cmplq %r12, %rbx
    jne .outer
    
.syrk_done:
    popq %r11
    popq %r10
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size syrk, .-syrk
