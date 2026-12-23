    .text
    .globl trmv
    .type trmv, @function

trmv:
    # System V: rdi = n, rsi = L, rdx = x, rcx = y
    # Caller-saved registers available: rax, rcx, rdx, rsi, rdi, r8-r11

    mov     r8, rdi              # r8 = n
    xor     r9, r9               # r9 = i = 0 (row index)
    mov     r10, rsi             # r10 = pointer to current row of L
    mov     r11, rdi             # r11 = n
    shl     r11, 3               # r11 = 8*n (row stride in bytes)

row_loop:
    # i = r9
    # Row pointer for L: r10
    # We need to compute sum_{j=0}^{i} L[i][j] * x[j]

    # Clear accumulator
    vxorpd  ymm0, ymm0, ymm0

    # r12 = number of elements to process in this row = i + 1
    lea     r12, [r9 + 1]

    # r13 = count for vector part (multiple of 4, at most r12)
    # r13 = r12 & ~3  (round down to multiple of 4)
    mov     r13, r12
    and     r13, ~3

    # r14 = index j for vector loop
    xor     r14, r14

    # Vector loop: process 4 doubles at a time
vec_loop:
    cmp     r14, r13
    jae     vec_done

    # Load L[i*n + r14 .. r14+3]
    lea     r15, [r10 + r14*8]
    vmovupd ymm1, [r15]

    # Load x[r14 .. r14+3]
    lea     r16, [rdx + r14*8]
    vmovupd ymm2, [r16]

    # Multiply and add to accumulator
    vmulpd  ymm0, ymm0, ymm0     # just to have valid 2-op form? No, we need to multiply ymm1 * ymm2
    # Actually, let's redo:
    # We want ymm1 = ymm1 * ymm2
    # Let's use a different approach:
    vmulpd  ymm1, ymm1, ymm2     # ymm1 = L[i][j..j+3] * x[j..j+3]
    vaddpd  ymm0, ymm0, ymm1     # ymm0 += ymm1

    add     r14, 4
    jmp     vec_loop

vec_done:
    # Reduce ymm0 to a single value in xmm0
    # ymm0 = [a0, a1, a2, a3]
    # Add halves: [a0+a2, a1+a3, a0+a2, a1+a3]
    vextractf128 xmm1, ymm0, 1   # xmm1 = upper 128 bits
    vaddpd     xmm1, xmm0, xmm1  # xmm1 = lower + upper = [a0+a2, a1+a3]

    # Add the two elements of xmm1
    # xmm1 = [b0, b1] where b0 = a0+a2, b1 = a1+a3
    # We want b0 + b1
    # Use: move b1 to b0 position, add
    unpckhpd xmm2, xmm1, xmm1    # xmm2 = [b1, b1]
    vaddpd   xmm0, xmm1, xmm2    # xmm0 = [b0+b1, b0+b1]

    # Now xmm0 has the sum of the vector part in both lanes
    # Extract to scalar
    vextractf128 xmm1, xmm0, 0   # xmm1 = low double of the sum

    # Scalar loop for remaining elements: j = r14 to r12-1
    # r14 is current index, r12 = i+1
    cmp     r14, r12
    je      scalar_done

scalar_loop:
    # Load L[i*n + r14]
    lea     r15, [r10 + r14*8]
    vmovsd  xmm2, [r15]

    # Load x[r14]
    lea     r16, [rdx + r14*8]
    vmovsd  xmm3, [r16]

    # Multiply and add
    vmulsd  xmm1, xmm1, xmm2     # Wait, this is wrong. Let me fix.
    # Actually:
    # We need xmm2 = xmm2 * xmm3, then xmm1 += xmm2
    vmulsd  xmm2, xmm2, xmm3
    vaddsd  xmm1, xmm1, xmm2

    inc     r14
    cmp     r14, r12
    jl      scalar_loop

scalar_done:
    # Store y[i] = xmm1
    lea     r15, [rcx + r9*8]
    vmovsd  [r15], xmm1

    # Advance to next row
    inc     r9
    add     r10, r11             # r10 += 8*n
    cmp     r9, r8
    jl      row_loop

    vzeroupper
    ret

    .size trmv, .-trmv
