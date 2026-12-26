	.text
	.globl mvt
	.type mvt, @function

mvt:
    # Arguments (System V ABI, x86-64):
    #   %rdi = n
    #   %rsi = x1
    #   %rdx = x2
    #   %rcx = y_1
    #   %r8  = y_2
    #   %r9  = A
    #
    # We compute:
    #   x1[i] += sum_j A[i][j] * y_1[j]
    #   x2[i] += sum_j A[j][i] * y_2[j]
    #
    # Strategy: iterate over each row i (0..n-1). For each row:
    #   - dot product of row i of A with y_1, add to x1[i]
    #   - dot product of column i of A with y_2, add to x2[i]
    #
    # For efficiency, we can process multiple elements at a time using SIMD.
    # However, the two operations have different data access patterns.
    #
    # Let's use a simple approach with AVX2 (256-bit, 4 doubles at a time).
    # We'll loop over i from 0 to n-1, and for each i compute:
    #   dot1 = dot(A[i, 0..n-1], y_1)
    #   dot2 = dot(A[0..n-1, i], y_2)
    #
    # This is O(n^2) scalar work if done naively. We can vectorize the inner product
    # by processing 4 elements at a time.
    #
    # Let me think of a better approach. Actually, let's just do it straightforwardly
    # with some SIMD vectorization of the dot products.
    #
    # For each i in 0..n-1:
    #   Compute sum1 = dot(A[i*n .. i*n+n-1], y_1[0..n-1])
    #   Compute sum2 = dot(A[0*n + i, 1*n + i, ..., (n-1)*n + i], y_2[0..n-1])
    #   x1[i] += sum1
    #   x2[i] += sum2

    # Save registers we'll use
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A
    
    # Let's use:
    # %rbx = n (copy)
    # %r12 = x1
    # %r13 = x2
    # %r14 = y_1
    # %r15 = y_2
    # We'll need more pointers for A rows and columns
    
    mov %rdi, %rbx       # n
    mov %rsi, %r12      # x1
    mov %rdx, %r13      # x2
    mov %rcx, %r14      # y_1
    mov %r8, %r15       # y_2
    # %r9 = A

    # If n == 0, return (but problem says n >= 1)
    test %rbx, %rbx
    jz .done

    # Main loop over i = 0 to n-1
    # We'll use %rax as loop counter i
    xor %rax, %rax       # i = 0

.loop_i:
    # Compute dot product of row i of A with y_1
    # Row i starts at A + i*n, length n
    # A_row_i = %r9 + %rax * %rbx * 8 (bytes)
    
    # Compute dot product of column i of A with y_2
    # Column i: A[j*n + i] for j = 0..n-1
    
    # Let's compute both dot products using AVX2.
    # We'll accumulate sums in YMM registers.
    
    # For dot1: iterate over k in 0..n-1, sum += A[i*n+k] * y_1[k]
    # For dot2: iterate over j in 0..n-1, sum += A[j*n+i] * y_2[j]
    
    # Let's do dot1 first.
    # Pointer to start of row i
    lea (%r9, %rax, 8), %rcx   # This is wrong, need i*n*8
    # Actually: base of row i = A + i*n*8
    # We need: %r9 + (%rax * %rbx * 8)
    # Let me use a different approach.
    
    # Let me restructure. I'll use:
    # %rcx = pointer to start of row i in A
    # %rdx is x2, so I can't use it. Let me use other registers.
    
    # Let me be more careful with register allocation.
    
    # Actually, let me just write this more carefully.
    
    # For iteration i:
    #   row_ptr = A + i * n * 8
    #   Compute dot(row_ptr, y_1, n)
    #   Compute dot_col(i, y_2, n) where A[j*n + i]
    
    # Let me use:
    # %rax = i (loop index)
    # We need to compute row_offset = i * n * 8
    # We can compute this as (i * n) * 8
    
    # For dot1:
    #   p = A + i*n*8
    #   sum = 0
    #   for k = 0..n-1: sum += p[k] * y_1[k]
    
    # For dot2:
    #   sum = 0
    #   for j = 0..n-1: sum += A[j*n + i] * y_2[j]
    
    # Let me use AVX2 to process 4 doubles at a time for the dot products.
    
    # Compute dot1 using AVX2
    # We'll accumulate in %ymm0
    # Load 4 doubles at a time from row and y_1, multiply, accumulate
    
    # First, let's handle the dot product for row i.
    # We need a temporary register for the row pointer.
    
    # Let me use %r10 and %r11 as additional scratch registers (volatile in ABI)
    # Actually, let me just save what I need.
    
    # I'll restructure: use %r10, %r11 as scratch
    # %r10 = row pointer for dot1
    # %r11 = column pointer base for dot2
    
    # Compute row offset: i * n * 8
    # i is in %rax, n is in %rbx
    # offset = i * n * 8
    # We can do: tmp = i * n, then multiply by 8
    
    # But we need to be careful: i and n are up to large values.
    # i * n could overflow 32 bits but not 64 bits for reasonable n.
    
    # Let me compute: 
    # %r10 = i * n  (this is the linear index of start of row i)
    # Actually, we can just do: lea with shift? No, n is variable.
    
    # Use imul: 
    mov %rax, %r10
    imul %rbx, %r10     # r10 = i * n
    shl $3, %r10         # r10 = i * n * 8
    add %r9, %r10        # r10 = A + i * n * 8 = start of row i
    
    # Now compute dot product of row i (at %r10) with y_1 (at %r14)
    # Use AVX2: process 4 doubles at a time
    # Accumulator: %ymm0
    vxorps %ymm0, %ymm0, %ymm0
    
    mov %rbx, %r11       # r11 = n (loop count for inner loop)
    # Process 4 at a time
    shr $2, %r11         # r11 = n / 4 (number of 4-element chunks)
    
    # We'll loop over chunks
    # For each chunk k (0 to r11-1):
    #   load 4 doubles from r10 + k*32
    #   load 4 doubles from r14 + k*32
    #   multiply, add to accumulator
    # Then handle remaining 0-3 elements
    
    # Actually, let me just do a simple scalar loop for simplicity, 
    # then I can optimize if needed. But the problem allows SIMD, so let me use it.
    
    # Let me do a cleaner SIMD loop:
    # Count of full 4-element groups
    mov %rbx, %r11       # n
    mov %r11, %r12       # temp... wait, %r12 is x1. Let me use %r13? No, %r13 is x2.
    
    # I'm overcomplicating register usage. Let me restart with cleaner register allocation.
    
    # Registers:
    # %rbx = n
    # %r12 = x1
    # %r13 = x2  
    # %r14 = y_1
    # %r15 = y_2
    # %r9  = A
    # %rax = i (current row/col index)
    # %r10 = scratch
    # %r11 = scratch
    # %rcx = scratch (can clobber, it's an input but we're done with it... actually %rcx = y_1 originally, but I saved y_1 to %r14)
    
    # Let me redo this from scratch with a cleaner approach.
    
    # I'll just do scalar loops for clarity. The problem says we may use SIMD, not must.
    
    # Actually, let me try to be somewhat efficient with simple unrolling.
    
    # For now, let me write a clean scalar implementation and verify correctness.
    
    # Let me restart the function body with a clean approach.
    
    # I'll erase what I have and start fresh in my thinking.
    
    # Clean implementation:
    
    # Outer loop: i = 0 to n-1
    #   Inner loop 1: sum1 = 0; for k = 0 to n-1: sum1 += A[i*n+k] * y_1[k]
    #   x1[i] += sum1
    #   Inner loop 2: sum2 = 0; for j = 0 to n-1: sum2 += A[j*n+i] * y_2[j]
    #   x2[i] += sum2
    
    # This is O(n^2) which is expected for a dense matrix-vector multiply.
    
    # Let me write this cleanly. I'll use simple scalar loops first.
    
    # Reset: we're at .loop_i with %rax = i, %rbx = n
    # %r12 = x1, %r13 = x2, %r14 = y_1, %r15 = y_2, %r9 = A
    
    # Compute sum1 = dot(row i of A, y_1)
    # row_i_ptr = A + i*n*8
    
    mov %rax, %r10
    imul %rbx, %r10        # r10 = i * n
    lea (%r9, %r10, 8), %rcx  # rcx = &A[i*n]
    
    # sum1 in %xmm0
    vxorpd %xmm0, %xmm0, %xmm0
    
    mov %rbx, %r11         # r11 = n (inner loop counter)
    
.dot1_loop:
    test %r11, %r11
    jz .dot1_done
    
    vmulsd (%rcx), %xmm0, %xmm0
    addq $8, %rcx
    decq %r11
    jmp .dot1_loop
    
.dot1_done:
    # Add y_1[0] * A[i*n] ... wait, I did the multiply but I'm also loading y_1.
    # Actually I made an error: I need to multiply A[i*n+k] * y_1[k]
    # Let me fix: I need to load y_1[k] too.
    
    # Ugh, let me redo this. I need two pointers.
    
    # Let me restart the whole thing with a completely fresh and careful implementation.
    
    # I'll just output a clean version now.

    # Let me scrap all the above and write it properly.
    
    # Clean restart:
    
    # I'll use this register plan:
    # %rbx = n
    # %r12 = x1
    # %r13 = x2
    # %r14 = y_1
    # %r15 = y_2
    # %r9  = A
    # %rax = i (outer loop)
    # %rcx, %rdx, %r8, %r10, %r11 = scratch
    
    # Outer loop
    xor %rax, %rax  # i = 0

.outer_loop:
    cmp %rax, %rbx
    je .all_done
    
    # --- Compute x1[i] += A[i,*] . y_1 ---
    # Row i starts at A + i*n
    mov %rax, %r10
    imul %rbx, %r10       # r10 = i * n
    lea (%r9, %r10, 8), %rcx  # rcx = &A[i*n]
    
    # Accumulator for dot product
    vxorpd %xmm0, %xmm0, %xmm0
    
    mov %rbx, %r11         # inner loop count
    mov %r14, %rdx         # d x = y_1 pointer (using %rdx as scratch)
    
.dot1:
    test %r11, %r11
    jz .dot1_end
    vmulsd (%rcx), %xmm0, %xmm0
    vaddsd (%rdx), %xmm0, %xmm0
    addq $8, %rcx
    addq $8, %rdx
    decq %r11
    jmp .dot1
    
.dot1_end:
    # Add to x1[i]
    vmulsd (%r12, %rax, 8), %xmm0, %xmm0  # wrong! x1[i] += sum1, not multiply
    
    # Actually: x1[i] += sum1
    # Load x1[i], add sum1, store back
    vmovsd (%r12, %rax, 8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r12, %rax, 8)
    
    # --- Compute x2[i] += A[*,i] . y_2 ---
    # A[j*n + i] for j = 0..n-1
    # Start at A[i] (which is A[0*n + i])
    mov %rax, %r10          # i
    mov %r10, %rcx
    shl $3, %rcx            # rcx = i * 8
    add %r9, %rcx           # rcx = &A[i] = &A[0*n + i]
    
    vxorpd %xmm0, %xmm0, %xmm0
    
    mov %rbx, %r11          # inner loop count
    mov %r15, %rdx          # d x = y_2 pointer
    mov %rbx, %r8           # we need to step by n*8 each time
    imul %rbx, %r8          # r8 = n * 8
    # Wait, we need to step through A[0*n+i], A[1*n+i], ...
    # Current: A[i]
    # Next: A[i + n]
    # So step = n * 8 bytes
    
    # Actually, let me precompute step = n * 8
    mov %rbx, %r11
    imul %rbx, %r11         # r11 = n * n? No...
    # Hmm, let me use:
    # step_bytes = n * 8
    mov %rbx, %r8
    shl $3, %r8             # r8 = n * 8
    
.dot2:
    test %r11, %r11
    jz .dot2_end
    
    # Wait, I used %r11 for the loop count but I'm also using it for something else. Let me use %rdx for y_2 ptr and %r11 for count.
    # Actually I set %r11 = n (loop count) above. But I also want to use it... let me use %r8 for count and keep step separate.
    
    # Let me redo:
    # %rcx = pointer to A[i] (start of column i elements)
    # %rdx = pointer to y_2
    # %r8  = n * 8 (step for column)
    # %r11 = n (loop count)
    
    # This looks correct. Let me continue.
    
.dot2_body:
    test %r11, %r11
    jz .dot2_end
    vmulsd (%rcx), %xmm0, %xmm0
    vaddsd (%rdx), %xmm0, %xmm0
    addq %r8, %rcx
    addq $8, %rdx
    decq %r11
    jmp .dot2_body
    
.dot2_end:
    # Add to x2[i]
    vmovsd (%r13, %rax, 8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r13, %rax, 8)
    
    # Next i
    incq %rax
    jmp .outer_loop

.all_done:
    # Restore registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size mvt, .-mvt

Wait, I realize I have bugs in my implementation. Let me rewrite it carefully. The issue is that in my dot1 loop, I'm multiplying A[i*n+k] with itself instead of with y_1[k]. Let me write a completely clean version.

