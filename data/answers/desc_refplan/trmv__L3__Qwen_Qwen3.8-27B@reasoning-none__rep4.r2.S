.text
.globl trmv
.type trmv, @function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # System V calling convention: rdi, rsi, rdx, rcx are caller-saved
    # We need n throughout, and pointers that advance
    
    movq %rdi, %r12      # r12 = n
    movq %rsi, %r13      # r13 = pointer to current row of L
    movq %rdx, %r14      # r14 = x
    movq %rcx, %r15      # r15 = y
    
    xorl %r8d, %r8d      # r8 = i (row index) = 0
    
    # Precompute row stride in bytes: 8 * n
    movq %r12, %rax
    shlq $3, %rax
    movq %rax, %r11      # r11 = row stride (8*n bytes)
    
outer_loop:
    cmpq %r12, %r8
    jge  done
    
    # For row i = r8:
    # y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
    # Valid columns: 0 to i (inclusive), total = i+1
    
    leaq 1(,%r8), %r9    # r9 = i + 1 = number of valid entries in this row
    
    # Clear 256-bit accumulator
    vxorpd %ymm0, %ymm0, %ymm0
    
    # Vector part: process in chunks of 4 columns
    # Number of columns to process with vectors = (i+1) rounded down to multiple of 4
    movq %r9, %r10
    andq $-4, %r10       # r10 = (i+1) & ~3 = number of elements in vector part
    
    # If r10 == 0, skip to scalar part
    # Number of vector iterations = r10 / 4
    movq %r10, %rax
    shrq $2, %rax        # rax = r10 / 4
    movq %rax, %r9       # r9 = vector loop counter (we'll reuse r9)
    
    # Save the scalar start index
    movq %r10, %r10      # r10 already holds the number of vector-processed elements
    
vec_loop:
    testq %r9, %r9
    jz   scalar_part
    
    # Offset in bytes = 32 * (r9 - 1) from current position... 
    # Actually, we need to track the offset. Let's use a different approach:
    # Use rax as the byte offset, starting at 0 and incrementing by 32 each iteration
    
    # Wait, I need to be more careful. Let me restructure:
    # Use a register for the byte offset
    # Actually, let me use the fact that we process 4 elements at a time
    # Offset for k-th iteration (k=0,1,...) is 32*k
    
    # Let me restart the vector loop logic more carefully
    jmp  vec_loop_start
    
vec_loop_start:
    testq %r9, %r9
    jz   scalar_part
    
    decq %r9             # r9 = iteration index (now 0-based from end, or we can think of it differently)
    
    # Hmm, this is getting confused. Let me use a cleaner approach:
    # Use r10 as the byte offset, starting at 0
    # But r10 already holds the total vector elements count
    # Let me use a different register
    
    # Actually, let me just compute the offset from the remaining count
    # If r9 is the number of iterations remaining, and we process 4 elements each,
    # the current offset is (total_vec_elements - r9*4) * 8 bytes
    # But we didn't save total_vec_elements separately...
    
    # Let me restructure: use r10 as the loop counter (counting down), 
    # and compute offset as (r10 * 32) but r10 was the element count, not iteration count
    # 
    # OK, cleanest approach: use a separate offset register
    # Let's use %rax for the byte offset into L row and x
    
    # I'll rewrite: the vector loop should use an offset that starts at 0 and increases by 32
    
    # Let me just redo this section properly in the final code

scalar_part:
    # Reduce ymm0 to scalar
    # ymm0 = [s0, s1, s2, s3]
    # vshufpd $0x4, %ymm0, %ymm0, %ymm1 -> ymm1 = [s2, s3, s0, s1]
    vshufpd $0x4, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # ymm0 = [s0+s2, s1+s3, s2+s0, s3+s1]
    # Use vextractf128 or shuffle to get the low and high halves
    # Simpler: shuffle to [s0+s2, s0+s2, s1+s3, s1+s3] then add
    # Or use vpermilps... let's use vshufpd again
    # vshufpd $0x1, %ymm0, %ymm0, %ymm1 -> ymm1 = [y1, y0, y3, y2]
    # Then vaddpd -> [y0+y1, y0+y1, y2+y3, y2+y3]
    # Then just take the low 64 bits
    vshufpd $0x1, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # ymm0[0] = total sum of vector part
    
    # Now scalar part: process columns from r10 to i (inclusive)
    # r10 = number of elements processed by vector = (i+1) & ~3
    # We need to process j from r10 to r8 (which is i)
    
    movq %r10, %rax      # rax = j = start of scalar part
    cmpq %r8, %rax
    jg   store_y          # if rax > r8, no scalar elements
    
scalar_loop:
    # j = rax
    movq %rax, %rbx
    shlq $3, %rbx         # rbx = 8 * j (byte offset)
    
    # Load L[i][j] and x[j], multiply, add to accumulator
    vmovsd (%r13, %rbx), %xmm1      # L row element
    vmulsd (%r14, %rbx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    incq %rax
    cmpq %r8, %rax
    jle  scalar_loop
    
store_y:
    # Store y[i]
    movq %r8, %rax
    shlq $3, %rax
    movsd %xmm0, (%r15, %rax)
    
    # Advance L row pointer by stride
    addq %r11, %r13
    
    incq %r8
    jmp  outer_loop
    
done:
    vzeroupper
    ret
.size trmv, .-trmv
