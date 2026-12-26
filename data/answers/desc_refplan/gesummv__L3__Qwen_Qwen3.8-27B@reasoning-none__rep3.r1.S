    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # System V AMD64:
    #   rdi = n
    #   rsi = A
    #   rdx = B
    #   rcx = tmp
    #   r8  = x
    #   r9  = y
    #   xmm0 = alpha
    #   xmm1 = beta

    mov     r12, rdi              # r12 = n
    mov     r13, rsi              # r13 = A base
    mov     r14, rdx              # r14 = B base
    mov     r15, r8               # r15 = x
    mov     r16, rcx              # r16 = tmp (use r16 to preserve rcx? No, we can use rcx)
    # Actually let's just keep pointers in registers and advance them

    # Save alpha and beta since we might clobber xmm0/xmm1? 
    # We won't clobber xmm0/xmm1 in the main loop, but let's be safe.
    vmovapd xmm6, xmm0            # xmm6 = alpha
    vmovapd xmm7, xmm1            # xmm7 = beta

    # Compute vector loop bound: n & -4
    mov     rax, r12
    and     rax, -4               # rax = vec_bound

    # Outer loop over rows i = 0 to n-1
    xor     r10d, r10d            # r10 = i = 0
    mov     rsi, r13              # rsi = A row pointer
    mov     rdx, r14              # rdx = B row pointer

.outer_loop:
    cmp     r10, r12
    jge     .done

    # Zero accumulators
    vpxor   ymm2, ymm2, ymm2      # ymm2 = 0.0 (sum_A)
    vpxor   ymm3, ymm3, ymm3      # ymm3 = 0.0 (sum_B)

    # Inner vector loop over columns j = 0 to vec_bound-1, step 4
    xor     r11d, r11d            # r11 = j = 0

.vec_loop:
    cmp     r11, rax
    jge     .vec_done

    # Load x[j..j+3]
    vmovupd ymm4, (r15, r11, 8)   # ymm4 = x[j..j+3]

    # Load A[i, j..j+3] and multiply
    vmovupd ymm5, (rsi, r11, 8)   # ymm5 = A[i, j..j+3]
    vmulpd  ymm5, ymm5, ymm4      # ymm5 = A * x
    vaddpd  ymm2, ymm2, ymm5      # ymm2 += ymm5

    # Load B[i, j..j+3] and multiply
    vmovupd ymm5, (rdx, r11, 8)   # ymm5 = B[i, j..j+3]
    vmulpd  ymm5, ymm5, ymm4      # ymm5 = B * x
    vaddpd  ymm3, ymm3, ymm5      # ymm3 += ymm5

    add     r11, 4                # j += 4
    jmp     .vec_loop

.vec_done:
    # Reduce ymm2 to scalar sum_A in xmm4[0]
    vextractf128 xmm4, ymm2, 0    # xmm4 = [a0, a1]
    vextractf128 xmm5, ymm2, 1    # xmm5 = [a2, a3]
    vaddpd     xmm4, xmm4, xmm5   # xmm4 = [a0+a2, a1+a3]
    vshufpd    xmm5, xmm4, 1      # xmm5 = [a1+a3, a1+a3, a0+a2, a0+a2]
    vaddpd     xmm4, xmm4, xmm5   # xmm4 = [sum_A, sum_A, ...]

    # Reduce ymm3 to scalar sum_B in xmm8[0]
    vextractf128 xmm8, ymm3, 0    # xmm8 = [b0, b1]
    vextractf128 xmm9, ymm3, 1    # xmm9 = [b2, b3]
    vaddpd     xmm8, xmm8, xmm9   # xmm8 = [b0+b2, b1+b3]
    vshufpd    xmm9, xmm8, 1      # xmm9 = [b1+b3, b1+b3, b0+b2, b0+b2]
    vaddpd     xmm8, xmm8, xmm9   # xmm8 = [sum_B, sum_B, ...]

    # Scalar loop for remaining j from vec_bound to n-1
    # r11 = vec_bound (i.e., n & -4)
    # Need to continue from j = r11 to n-1

.scalar_loop:
    cmp     r11, r12
    jge     .scalar_done

    # Load A[i, j] * x[j] and add to sum_A (xmm4)
    vmovsd   xmm9, (rsi, r11, 8)  # A[i, j]
    vmulsd   xmm9, xmm9, (r15, r11, 8)  # A[i, j] * x[j]
    vaddsd   xmm4, xmm4, xmm9     # sum_A += ...

    # Load B[i, j] * x[j] and add to sum_B (xmm8)
    vmovsd   xmm9, (rdx, r11, 8)  # B[i, j]
    vmulsd   xmm9, xmm9, (r15, r11, 8)  # B[i, j] * x[j]
    vaddsd   xmm8, xmm8, xmm9     # sum_B += ...

    inc     r11
    jmp     .scalar_loop

.scalar_done:
    # Now:
    # xmm4[0] = sum_A = A[i] · x
    # xmm8[0] = sum_B = B[i] · x
    # xmm6 = alpha, xmm7 = beta

    # Store tmp[i] = sum_A
    # tmp pointer is in rcx. Offset = i * 8 = r10 * 8
    mov     rax, r10
    shl     rax, 3
    vmovsd  (rcx, rax, 1), xmm4   # tmp[i] = sum_A

    # Compute y[i] = alpha * sum_A + beta * sum_B
    vmulsd   xmm9, xmm6, xmm4     # xmm9 = alpha * sum_A
    vmulsd   xmm10, xmm7, xmm8    # xmm10 = beta * sum_B
    vaddsd   xmm9, xmm9, xmm10    # xmm9 = y[i]

    # Store y[i]
    # y pointer is in r9. Offset = i * 8
    mov     rax, r10
    shl     rax, 3
    vmovsd  (r9, rax, 1), xmm9    # y[i] = ...

    # Advance row pointers by 8 * n bytes
    mov     rax, r12
    shl     rax, 3
    add     rsi, rax              # A row pointer += 8*n
    add     rdx, rax              # B row pointer += 8*n

    inc     r10                   # i++
    jmp     .outer_loop

.done:
    vzeroupper
    ret

    .size gesummv, .-gesummv
