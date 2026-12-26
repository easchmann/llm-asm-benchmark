    .globl mvt
    .type mvt, @function

mvt:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15

    # Arguments (System V AMD64 ABI):
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    mov     r12, rsi          # r12 = x1
    mov     r13, rdx          # r13 = x2
    mov     r14, rcx          # r14 = y_1
    mov     r15, r8           # r15 = y_2
    mov     rbx, r9           # rbx = A
    mov     r10, rdi          # r10 = n
    lea     rbp, [rdi*8]      # rbp = n*8 (row stride in bytes)

    # ============ Part 1: x1[i] += (A * y_1)[i] ============
    # For each row i: x1[i] += dot(A[i*n..i*n+n-1], y_1[0..n-1])
    mov     rax, r10          # outer loop counter (rows)
    mov     rcx, rbx          # pointer to current row of A

.Lp1_outer:
    test    rax, rax
    jz      .Lp1_done

    # Zero accumulators (4 YMM for SIMD, 1 XMM for scalar tail)
    vpxorpd ymm0, ymm0, ymm0
    vpxorpd ymm1, ymm1, ymm1
    vpxorpd ymm2, ymm2, ymm2
    vpxorpd ymm3, ymm3, ymm3
    vpxorpd ymm5, ymm5, ymm5

    mov     r8, rcx           # r8 = A row pointer
    mov     r9, r14           # r9 = y_1 pointer
    mov     rdx, r10
    shr     rdx, 5            # rdx = n / 32 (main loop iterations)

.Lp1_main:
    test    rdx, rdx
    jz      .Lp1_tail

    vmulpd  ymm4, [r8], [r9]
    vaddpd  ymm0, ymm0, ymm4
    vmulpd  ymm4, [r8+32], [r9+32]
    vaddpd  ymm1, ymm1, ymm4
    vmulpd  ymm4, [r8+64], [r9+64]
    vaddpd  ymm2, ymm2, ymm4
    vmulpd  ymm4, [r8+96], [r9+96]
    vaddpd  ymm3, ymm3, ymm4

    add     r8, 128
    add     r9, 128
    dec     rdx
    jmp     .Lp1_main

.Lp1_tail:
    # Process remaining (n mod 32) elements scalar
    mov     rdx, r10
    and     rdx, 31

.Lp1_tail_loop:
    test    rdx, rdx
    jz      .Lp1_tail_done
    vmulsd  xmm4, [r8], [r9]
    vaddsd  xmm5, xmm5, xmm4
    add     r8, 8
    add     r9, 8
    dec     rdx
    jmp     .Lp1_tail_loop

.Lp1_tail_done:
    # Horizontal sum: reduce ymm0+ymm1+ymm2+ymm3 to a scalar
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm2, ymm2, ymm3
    vaddpd  ymm0, ymm0, ymm2
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm0, xmm0, xmm1
    vshufpd xmm1, xmm0, xmm0, 1
    vaddsd  xmm0, xmm0, xmm1
    # Add scalar tail contribution
    vaddsd  xmm0, xmm0, xmm5

    # x1[i] += result
    vaddsd  xmm4, [r12], xmm0
    vmovsd  [r12], xmm4

    # Advance to next row
    add     r12, 8            # x1 pointer
    add     rcx, rbp          # A row pointer
    dec     rax
    jmp     .Lp1_outer

.Lp1_done:

    # ============ Part 2: x2[i] += (A^T * y_2)[i] ============
    # For each row j: x2 += y_2[j] * A[j,:]
    # This accumulates x2[i] += A[j*n+i] * y_2[j] for all i
    mov     rax, r10          # outer loop counter (rows)
    mov     rcx, rbx          # pointer to current row of A

.Lp2_outer:
    test    rax, rax
    jz      .Lp2_done

    # Broadcast y_2[j] to all 8 lanes
    vmovsd  xmm4, [r15]
    vbroadcastsd ymm4, xmm4

    mov     r8, rcx           # r8 = A row pointer
    mov     r9, r13           # r9 = x2 pointer (always starts at x2[0])
    mov     r11, r10
    shr     r11, 3            # r11 = n / 8

.Lp2_main:
    test    r11, r11
    jz      .Lp2_tail

    vmulpd  ymm5, ymm4, [r8]
    vaddpd  ymm5, ymm5, [r9]
    vmovupd [r9], ymm5

    add     r8, 64
    add     r9, 64
    dec     r11
    jmp     .Lp2_main

.Lp2_tail:
    mov     r11, r10
    and     r11, 7

.Lp2_tail_loop:
    test    r11, r11
    jz      .Lp2_tail_done
    vmulsd  xmm5, [r8], xmm4
    vaddsd  xmm5, xmm5, [r9]
    vmovsd  [r9], xmm5
    add     r8, 8
    add     r9, 8
    dec     r11
    jmp     .Lp2_tail_loop

.Lp2_tail_done:
    # Advance to next row
    add     rcx, rbp          # A row pointer
    add     r15, 8            # y_2 pointer
    dec     rax
    jmp     .Lp2_outer

.Lp2_done:

    vzeroupper
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

    .size mvt, .-mvt
