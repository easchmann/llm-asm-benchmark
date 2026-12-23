.section .text
.globl trmv
.type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbp          # rbp = n
    movq %rsi, %r12          # r12 = L
    movq %rdx, %r13          # r13 = x
    movq %rcx, %r14          # r14 = y

    testq %rbp, %rbp
    jle .L_return            # n >= 1 per spec, but be safe

    xorq %rbx, %rbx          # rbx = i = 0

.L_outer_loop:
    # Compute y[i] = sum_{j=0..i} L[i*n + j] * x[j]
    # We will accumulate in xmm0 (scalar double)

    vxorpd %xmm0, %xmm0, %xmm0   # sum = 0

    # Vectorized loop: process 4 doubles per iteration (AVX2, 256-bit = 4 doubles)
    # j goes from 0 to i, step 4
    xorq %r15, %r15          # r15 = j = 0
    leaq (%r12,%rbx,8), %r8  # r8 = &L[i*n]  (base of row i)
    # Note: L[i*n + j] is at r8 + r15*8
    # x[j] is at r13 + r15*8

    # We'll use a simple scalar loop for the tail, but vectorized for the main part.
    # However, i changes each outer iteration, so vectorizing inner loop with variable bound is tricky.
    # Instead, we can use a scalar loop for simplicity and because n is not known to be large.
    # But requirements allow AVX2, so we should use it for performance.

    # Let's do a hybrid: vectorized for chunks of 4, scalar for remainder.
    # Since i is in rbx, we can compute number of full 4-element chunks: (i+1)/4
    # But we need to be careful with bounds.

    # For now, implement a clean scalar version first, then optimize if needed.
    # Actually, the problem expects high performance. Let's do vectorized inner loop.

    # We'll use ymm registers for 4 doubles at a time.
    # Inner loop: for j = 0; j <= i; j += 4
    # Load 4 elements from L row, 4 from x, multiply, add to accumulator.
    # Accumulator can be a ymm register (4 partial sums), then horizontal add at end.

    vxorpd %ymm1, %ymm1, %ymm1   # ymm1 = vector accumulator (4 partial sums)

    movq %rbx, %r8               # r8 = i
    incq %r8                     # r8 = i+1 (number of elements)
    shrq $2, %r8                 # r8 = (i+1)/4  (number of full 4-element chunks)
    testq %r8, %r8
    jz .L_scalar_loop

.L_vector_loop:
    # Load 4 doubles from L[i*n + j]
    vmovupd (%r12,%rbx,8,%r15,8), %ymm2   # This addressing is wrong: L is row-major, row i starts at L + i*n.
    # We need base of row i: L + i*n*8 bytes.
    # Let's compute row base once.
    # Better: before inner loop, compute row_base = r12 + rbx * n * 8
    # But n is in rbp. We can compute row_base = r12 + rbx * rbp * 8.
    # Since we are in inner loop, we should compute row_base before inner loop.

    # Let's restructure: compute row_base before inner loop.
    jmp .L_restructure

# We'll rewrite the function with proper structure.
# But we are in the middle of code. Let's just write the whole function correctly.

# Actually, let's write the complete function from scratch in the answer.
# The above was just scratch. I'll provide the final optimized code.

# Wait, the user wants the complete .S file. I should output the final code.

# Let me design the optimal implementation:
# Outer loop over i from 0 to n-1
# For each i:
#   row_base = L + i * n
#   sum = 0
#   Vectorized loop j=0 to i step 4:
#       load 4 from row_base+j, 4 from x+j
#       mul, add to ymm_acc
#   Horizontal sum of ymm_acc -> scalar
#   Scalar loop for remainder j
#   Store sum to y[i]

# We need to compute i*n efficiently. Can keep a running pointer or multiply.
# Since n is in rbp, we can do imul for each i, or maintain row_ptr += n.
# Maintain row_ptr: start at L, each iteration add n*8 bytes.

# Let's write the code properly.

.section .text
.globl trmv
.type trmv, @function
trmv:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbp          # n
    movq %rsi, %r12          # L
    movq %rdx, %r13          # x
    movq %rcx, %r14          # y

    testq %rbp, %rbp
    jle .L_return

    # row_ptr = L (current row start)
    movq %r12, %r15          # r15 = row_ptr
    xorq %rbx, %rbx          # i = 0

.L_outer:
    # Compute y[i] = sum_{j=0..i} L[i*n+j] * x[j]
    # row_ptr = L + i*n
    # We'll use ymm0 as vector accumulator (4 partial sums)
    vxorpd %ymm0, %ymm0, %ymm0

    # Number of elements in this row = i+1
    leaq 1(%rbx), %r8        # r8 = i+1
    # Number of full 4-element chunks
    movq %r8, %r9
    shrq $2, %r9             # r9 = (i+1)/4
    testq %r9, %r9
    jz .L_scalar_only

    xorq %r10, %r10          # j = 0 (chunk index)

.L_vector_inner:
    # Load 4 doubles from L[row_ptr + j*4] -> actually j*4 elements, so byte offset j*32
    # r15 = row_ptr, r10 = chunk index (each chunk 4 elements)
    vmovupd (%r15,%r10,8), %ymm1       # Load 4 doubles from L (since each double 8 bytes, chunk index * 4 elements * 8 = chunk index * 32? Wait.
    # Addressing: (%r15, %r10, 8) means r15 + r10*8. But r10 is chunk index (0,1,2...). Each chunk is 4 doubles = 32 bytes.
    # So we need scale 32. But x86 addressing scale only 1,2,4,8.
    # So we can't directly scale by 32. We can use byte offset: r10*32 = r10*8*4.
    # Better: keep a byte pointer for L and x.
    # Let's use r11 as byte offset for j.
    # Actually, we can increment pointers by 32 each iteration.
    # Let's restructure inner loop with pointer increments.

    jmp .L_restructure2

# I'm spending too much time restructuring in comments. Let me just write the final correct assembly.

# Final version:
# Use rsi = L, rdx = x, rcx = y, rdi = n
# Outer loop i from 0 to n-1
#   row = L + i*n
#   sum = 0
#   j = 0
#   while j+3 <= i:
#       load 4 from row+j, 4 from x+j
#       mul, add to ymm_acc
#       j += 4
#   horizontal add ymm_acc -> sum
#   while j <= i:
#       sum += row[j] * x[j]
#       j++
#   y[i] = sum

# We'll use registers:
# rbp = n (saved)
# r12 = L
# r13 = x
# r14 = y
# r15 = row pointer (updated each outer loop)
# rbx = i
# r8, r9, r10, r11 for inner loop

# Horizontal add of ymm0 (4 doubles) to scalar:
# vextractf128 $1, %ymm0, %xmm1
# vaddpd %xmm1, %xmm0, %xmm0
# vhaddpd %xmm0, %xmm0, %xmm0
# vmovsd %xmm0, sum

# Let's write it cleanly.

.section .text
.globl trmv
.type trmv, @function
trmv:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbp          # n
    movq %rsi, %r12          # L
    movq %rdx, %r13          # x
    movq %rcx, %r14          # y

    testq %rbp, %rbp
    jle .L_return

    movq %r12, %r15          # r15 = current row pointer (starts at L)
    xorq %rbx, %rbx          # i = 0

.L_outer_loop:
    # Initialize vector accumulator
    vxorpd %ymm0, %ymm0, %ymm0

    # Number of elements in this row: i+1
    leaq 1(%rbx), %r8        # r8 = i+1
    # Vector loop count: (i+1) / 4
    movq %r8, %r9
    shrq $2, %r9             # r9 = number of 4-element chunks
    testq %r9, %r9
    jz .L_scalar_tail

    # Pointers for vector loop
    movq %r15, %r10          # r10 = L_row pointer
    movq %r13, %r11          # r11 = x pointer
    xorq %r8, %r8            # chunk counter = 0

.L_vector_loop:
    vmovupd (%r10), %ymm1    # Load 4 doubles from L
    vmovupd (%r11), %ymm2    # Load 4 doubles from x
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %r10           # Advance L pointer by 4*8=32 bytes
    addq $32, %r11           # Advance x pointer by 32 bytes
    incq %r8
    cmpq %r9, %r8
    jb .L_vector_loop

    # Horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # Now xmm0[0] = sum of 4 partial sums
    # We'll keep this in xmm0 and add scalar tail to it.

.L_scalar_tail:
    # Remainder elements: (i+1) % 4
    # r8 = i+1, r9 = (i+1)/4, so remainder = r8 - r9*4
    # But we can compute j_start = r9 * 4
    leaq (%r9,%r9,2), %r8    # r8 = r9*3? No, r9*4 = r9*4.
    salq $2, %r9             # r9 = chunk_count * 4 = number of elements processed
    # Actually, we have r9 = chunk_count, we want element index = chunk_count * 4
    movq %r9, %r8
    salq $2, %r8             # r8 = j_start (element index)
    # But we already advanced pointers in vector loop. Better to use the advanced pointers.
    # After vector loop, r10 points to L[row + j_start], r11 points to x[j_start]
    # Number of remaining elements = (i+1) - j_start
    movq %rbx, %r9
    incq %r9                 # r9 = i+1
    subq %r8, %r9            # r9 = remaining count
    testq %r9, %r9
    jz .L_store_result

    # Scalar loop for remainder
    # We have partial sum in xmm0 (low 64 bits). We'll add to it using scalar instructions.
    # Convert xmm0 to scalar register? Or use vmovsd to memory and back? 
    # Better: keep in xmm0, use vmovsd to load each product and vaddsd.
    # But we need to multiply L and x elements.
    # We can do scalar FPU instructions: mulsd, addsd.
    # Since we have AVX, we can use vmovsd, vmulsd, vaddsd.

    # Move xmm0 low to xmm3 for accumulation
    vmovapd %xmm0, %xmm3

.L_scalar_loop:
    vmovsd (%r10), %xmm1     # Load L element
    vmovsd (%r11), %xmm2     # Load x element
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    addq $8, %r10
    addq $8, %r11
    decq %r9
    jnz .L_scalar_loop

    vmovapd %xmm3, %xmm0

.L_store_result:
    vmovsd %xmm0, (%r14)     # Store y[i]

    # Next row
    addq %rbp, %r15          # row_ptr += n (in elements). But r15 is in bytes? 
    # Wait: r15 is pointer to double, so adding n means add n*8 bytes.
    # We have been using r15 as byte pointer? No, we used r15 as double pointer (8-byte elements).
    # In vector loop, we did addq $32, %r10 (bytes). So r10 is byte pointer.
    # But r15 was set to %r12 (L) which is byte pointer.
    # Then we did movq %r15, %r10. So r15 is byte pointer.
    # To advance to next row: row_ptr += n * 8 bytes.
    # n is in rbp (elements). So we need to add rbp*8.
    leaq (%r15,%rbp,8), %r15 # r15 += n*8

    incq %rbx                # i++
    cmpq %rbp, %rbx
    jb .L_outer_loop

.L_return:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size trmv, .-trmv
