    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Inputs: rdi=n, rsi=L, rdx=x, rcx=y
    # System V ABI: caller-saved registers
    # r12 = x pointer
    # r13 = y pointer
    # r14 = n
    # r15 = 8*n (row stride in bytes)
    # r8  = current row pointer (L[i])
    # r9  = i (row index)
    # r10 = i + 1
    # r11 = (i+1) & ~3 (number of vector elements)

    mov     r12, rdx            # r12 = x pointer
    mov     r13, rcx            # r13 = y pointer
    mov     r14, rdi            # r14 = n
    imul    r15, rdi, 8         # r15 = 8*n (row stride in bytes)

    mov     r8, rsi             # r8 = current row pointer (L[i])
    xor     r9d, r9d            # r9 = i = 0

.L_row_loop:
    cmp     r9, r14
    jge     .L_done

    # i = r9
    # Number of valid entries in this row = i + 1
    lea     r10, [r9 + 1]       # r10 = i + 1
    mov     r11, r10
    and     r11, r11, -4        # r11 = vec_count = (i+1) & ~3

    # Clear ymm0 for accumulation
    vpxor   ymm0, ymm0, ymm0

    # Vector loop: process 4 elements at a time for j = 0, 4, 8, ... < vec_count (r11)
    xor     r11, r11            # Wait, I used r11 for vec_count, need a different register for j
    # Let me restructure: use rbx for j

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
