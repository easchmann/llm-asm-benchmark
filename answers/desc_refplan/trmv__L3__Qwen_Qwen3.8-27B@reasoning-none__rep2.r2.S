    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Inputs: rdi=n, rsi=L, rdx=x, rcx=y
    # System V ABI: caller-saved registers we will use: r8, r9, r10, r11, rax, rbx, r12, r13, r14, r15
    # We preserve r12-r15 for x, y, n, stride; r8 for row pointer; r9 for i; r10 for i+1; r11 for j

    mov     r12, rdx            # r12 = x pointer
    mov     r13, rcx            # r13 = y pointer
    mov     r14, rdi            # r14 = n
    mov     r15, rdi            # r15 = n (for stride calculation)
    imul    r15, r15, 8         # r15 = 8*n (row stride in bytes)

    mov     r8, rsi             # r8 = current row pointer (L[i])
    xor     r9, r9              # r9 = i = 0

.L_row_loop:
    cmp     r9, r14
    jge     .L_done

    # i = r9
    # Number of valid entries in this row = i + 1
    lea     r10, [r9 + 1]       # r10 = i + 1
    and     r11, r10, -4        # r11 = vec_count = (i+1) & ~3 (multiple of 4, <= i+1)
    
    # Clear ymm0 for accumulation
    vpxor   ymm0, ymm0, ymm0
    
    # Vector loop: process 4 elements at a time for j = 0, 4, 8, ... < vec_count (r11)
    xor     rbx, rbx            # rbx = j (current vector index)

.L_vec_loop:
    cmp     rbx, r11
    jge     .L_scalar_part
    
    # Load L[i][j..j+3]
    # L is at r8 + 8*j
    vmovupd ymm1, 0(r8, rbx, 8)
    # Load x[j..j+3]
    vmovupd ymm2, 0(r12, rbx, 8)
    # Multiply
    vmulpd  ymm2, ymm1, ymm2
    # Add to accumulator
    vaddpd  ymm0, ymm0, ymm2
    
    add     rbx, 4
    jmp     .L_vec_loop

.L_scalar_part:
    # Reduce ymm0 (4 doubles) to a single scalar
    # ymm0 = [d0, d1, d2, d3]
    # Sum = d0 + d1 + d2 + d3
    
    # Method:
    # 1. vpermilpd to get [d1, d0, d3, d2]
    # 2. Add to get [d0+d1, d1+d0, d2+d3, d3+d2]
    # 3. Extract low 128 bits: xmm0 = [d0+d1, d1+d0]
    # 4. Extract high 128 bits: xmm1 = [d2+d3, d3+d2]
    # 5. Add scalar parts: vaddsd
    
    vpermilpd ymm1, ymm0, 0x21   # ymm1 = [d1, d0, d3, d2]
    vaddpd    ymm0, ymm0, ymm1   # ymm0 = [d0+d1, d1+d0, d2+d3, d3+d2]
    
    vmovsd    xmm0, ymm0         # xmm0 = d0+d1 (low 64 bits)
    vextractf128 xmm1, ymm0, 1   # xmm1 = [d2+d3, d3+d2]
    vmovsd    xmm1, xmm1         # xmm1 = d2+d3 (low 64 bits of xmm1)
    vaddsd    xmm0, xmm0, xmm1   # xmm0 = total sum
    
    # Scalar part: process remaining elements j from rbx to i (inclusive)
    # rbx is currently the index where vector loop stopped (first index >= vec_count)
    # We need to process from rbx to r9 (i), inclusive.

.L_scalar_loop:
    cmp     rbx, r9
    jg      .L_store_result
    
    vmovsd  xmm1, 0(r8, rbx, 8)  # L[i][j]
    vmulsd  xmm1, xmm1, 0(r12, rbx, 8) # * x[j]
    vaddsd  xmm0, xmm0, xmm1
    
    inc     rbx
    jmp     .L_scalar_loop

.L_store_result:
    # Store result to y[i]
    # y is at r13, index i (r9)
    vmovsd  0(r13, r9, 8), xmm0
    
    # Advance to next row
    add     r8, r15            # r8 += 8*n
    inc     r9                 # i++
    
    jmp     .L_row_loop

.L_done:
    vzeroupper
    ret
    .size trmv, .-trmv
    .end
