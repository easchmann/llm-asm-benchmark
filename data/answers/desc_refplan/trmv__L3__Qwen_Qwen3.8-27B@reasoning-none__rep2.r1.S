    .text
    .globl trmv
    .type trmv, @function
trmv:
    # Inputs: rdi=n, rsi=L, rdx=x, rcx=y
    # Save x and y pointers in callee-saved-ish registers (we'll just use r12/r13)
    # Actually, let's use r12 for x, r13 for y, r14 for n, r15 for row_stride (8*n)
    
    mov     r12, rdx         # r12 = x
    mov     r13, rcx         # r13 = y
    mov     r14, rdi         # r14 = n
    mov     r15, rdi         # r15 = 8*n
    imul    r15, r15, 8      # r15 = n * 8
    
    mov     r8, rsi          # r8 = current row pointer (L[i])
    xor     r9, r9           # r9 = i = 0 (row index)

.L_row_loop:
    cmp     r9, r14
    jge     .L_done

    # i = r9
    # Number of valid entries in this row = i + 1
    lea     r10, [r9 + 1]    # r10 = i + 1
    and     r11, r10, -4     # r11 = (i+1) & ~3 (multiple of 4, <= i+1)
    
    # Clear ymm0 for accumulation
    vpxor   ymm0, ymm0, ymm0
    
    # Vector part: process 4 elements at a time for j = 0, 4, 8, ... < r11
    mov     r11, r11         # r11 is the count of vector elements (multiple of 4)
    # We need to iterate while processed < r11
    # Let's use a counter or compare index.
    # Since r11 is small (<= n), and we step by 4, we can do a simple loop.
    # Let's use a temporary index j.
    
    xor     r11, r11         # r11 = j (current vector index, reused)
    # Wait, I used r11 for the count. Let's store count in a different register.
    # Let's re-plan registers for the inner loop.
    # r8 = L row ptr
    # r12 = x ptr
    # r9 = i (row idx)
    # r10 = i+1
    # r11 = vec_count = (i+1) & ~3
    # r14 = n
    # r15 = row_stride
    # r13 = y ptr
    # rax, rbx, rcx, rdx, rsi, rdi are free/caller saved.
    # Let's use r11 as the loop counter for the vector part.
    # We need to save vec_count. Let's use rax for vec_count.
    
    # Redo the start of the row loop body to be clean.
    .L_row_body:
    lea     r10, [r9 + 1]    # r10 = i + 1
    and     rax, r10, -4     # rax = vec_count = (i+1) & ~3
    
    vpxor   ymm0, ymm0, ymm0
    
    # Vector loop
    xor     r11, r11         # r11 = j = 0
.L_vec_loop:
    cmp     r11, rax
    jge     .L_scalar_part
    
    # Load L[i][j..j+3]
    # L is at r8 + 8*j
    vmovupd ymm1, 0(r8, r11, 8)
    # Load x[j..j+3]
    vmovupd ymm2, 0(r12, r11, 8)
    # Multiply
    vmulpd  ymm2, ymm1, ymm2
    # Add to accumulator
    vaddpd  ymm0, ymm0, ymm2
    
    add     r11, 4
    jmp     .L_vec_loop

.L_scalar_part:
    # Reduce ymm0 (4 doubles) to a single scalar
    # ymm0 = [d0, d1, d2, d3]
    # Sum = d0 + d1 + d2 + d3
    # Method:
    # 1. Extract high 128 bits (d2, d3) into ymm1 (or xmm)
    # 2. Add to low 128 bits (d0, d1)
    # 3. Add the two doubles in the result.
    
    # Get low 128 bits
    vmovsd  xmm0, ymm0       # xmm0 = d0
    # This only gets d0. We need d1, d2, d3.
    
    # Better reduction:
    # vextractf128 xmm1, ymm0, 1  # xmm1 = [d2, d3]
    # vaddpd xmm0, ymm0, xmm1     # xmm0 = [d0+d2, d1+d3]
    # Now add d0+d2 and d1+d3.
    # vaddsd xmm0, xmm0, [xmm0+8] -> can't do self ref like that easily without temp.
    
    # Let's do:
    # vmovsd xmm0, ymm0           # xmm0 = d0
    # vextractf128 ymm1, ymm0, 1  # No, source must be ymm.
    
    # Let's use:
    # vpermilpd ymm1, ymm0, 0x21  # ymm1 = [d1, d0, d3, d2]
    # vaddpd ymm0, ymm0, ymm1    # ymm0 = [d0+d1, d1+d0, d2+d3, d3+d2]
    # Now we have [sum1, sum1, sum2, sum2]
    # vmovsd xmm0, ymm0           # xmm0 = sum1
    # We need sum2. It's at offset 16 in ymm0.
    # vextractf128 ymm1, ymm0, 1  # ymm1 = [sum2, sum2]
    # vmovsd xmm1, ymm1           # xmm1 = sum2
    # vaddsd xmm0, xmm0, xmm1     # Total sum
    
    vpermilpd ymm1, ymm0, 0x21   # ymm1 = [d1, d0, d3, d2]
    vaddpd    ymm0, ymm0, ymm1   # ymm0 = [d0+d1, d1+d0, d2+d3, d3+d2]
    
    vmovsd    xmm0, ymm0         # xmm0 = d0+d1
    vextractf128 ymm1, ymm0, 1   # ymm1 = [d2+d3, d3+d2]
    vmovsd    xmm1, ymm1         # xmm1 = d2+d3
    vaddsd    xmm0, xmm0, xmm1   # xmm0 = total sum
    
    # Scalar part: process remaining elements j from r11 (vec_count) to i
    # r11 is currently vec_count from the vector loop exit? No, r11 was the loop counter.
    # At exit of .L_vec_loop, r11 >= rax.
    # The last processed was r11-4.
    # The next index to process is r11.
    # But r11 might have advanced beyond rax.
    # Actually, the loop exits when r11 >= rax.
    # If rax=4, r11 starts 0, process 0-3, r11 becomes 4. 4>=4, exit.
    # So r11 is the next index to process.
    # We need to process from r11 to r9 (inclusive).
    
.L_scalar_loop:
    cmp     r11, r9
    jg      .L_store_result
    
    vmovsd  xmm1, 0(r8, r11, 8)  # L[i][j]
    vmulsd  xmm1, xmm1, 0(r12, r11, 8) # * x[j]
    vaddsd  xmm0, xmm0, xmm1
    
    inc     r11
    jmp     .L_scalar_loop

.L_store_result:
    # Store result to y[i]
    # y is at r13, index i (r9)
    vmovsd  0(r13, r9, 8), xmm0
    
    # Advance to next row
    add     r8, r15            # r8 += 8*n
    inc     r9                 # i++
    
    # Jump back to row loop check
    cmp     r9, r14
    jl      .L_row_loop       # Note: .L_row_loop checks jge, so we can jump there or here.
    # Actually, my .L_row_loop uses jge to exit.
    # So if we jump to .L_row_loop, it will check again.
    # Let's jump to .L_row_loop.
    jmp     .L_row_loop

.L_done:
    vzeroupper
    ret
    .size trmv, .-trmv
    .end
