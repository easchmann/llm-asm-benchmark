	.text
	.globl trmv
	.type trmv, @function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # Use r8 = n, r9 = i (outer loop), r12 = stride (8*n)
    # Caller-saved: rax, rcx, rdx, rsi, rdi, r8-r11, xmm0-15
    # We only use caller-saved registers, so no need to save anything.

    mov     r8, rdi       # r8 = n
    imul    r12, rdi, 8   # r12 = 8 * n (row stride in bytes)

    xor     r9, r9        # r9 = i = 0

.L_outer:
    cmp     r9, r8
    jge     .L_done

    # r10 = i + 1
    lea     r10, [r9 + 1]

    # r11 = (i+1) & ~3  (number of elements to process in vector part)
    mov     r11, r10
    and     r11, -4

    # Accumulator: ymm0
    vxorpd  ymm0, ymm0, ymm0

    # Pointers for this row
    mov     rax, rsi      # rax = L + i*n (current row)

    # Vector part: process r11 elements in groups of 4
    # r11 is already a multiple of 4
    test    r11, r11
    jz      .L_scalar_start

.L_vec_loop:
    # Load 4 doubles from L row
    vmovapd ymm1, [rax]
    # Load 4 doubles from x
    vmovapd ymm2, [rdx]
    # Multiply
    vmulpd  ymm1, ymm1, ymm2
    # Add to accumulator
    vaddpd  ymm0, ymm0, ymm1

    # Advance pointers by 32 bytes (4 doubles)
    add     rax, 32
    add     rdx, 32

    # Decrement count by 4
    sub     r11, 4
    jnz     .L_vec_loop

.L_scalar_start:
    # r11 now = 0 (all vector parts done)
    # rax points to L[i][vector_end]
    # rdx points to x[vector_end]

    # Reduce ymm0 to scalar
    # ymm0 = [s0, s1, s2, s3]
    vmovdqu xmm1, [ymm0+16]  # high 128 bits of ymm0
    vmovdqu xmm0, [ymm0]     # low 128 bits of ymm0
    vaddpd  xmm0, xmm0, xmm1
    # xmm0 = [s0+s2, s1+s3]
    vshufps xmm1, xmm0, xmm0, 1  # swap: [s1+s3, s0+s2]
    vaddpd  xmm0, xmm0, xmm1
    # xmm0 = [s0+s1+s2+s3, s0+s1+s2+s3]

    # Scalar part: process remaining elements (r10 - original_r11 elements)
    # We need to compute how many scalar elements remain
    mov     r11, r10
    and     r11, -4       # original_r11 = (i+1) & ~3
    mov     r14, r10
    sub     r14, r11    # r14 = number of scalar elements

.L_scalar_loop:
    test    r14, r14
    je      .L_scalar_done

    # Load scalar L[i][j]
    vmovsd  xmm1, [rax]
    # Load scalar x[j]
    vmulsd  xmm1, xmm1, [rdx]
    # Add to accumulator
    vaddsd  xmm0, xmm0, xmm1

    # Advance pointers
    add     rax, 8
    add     rdx, 8
    dec     r14
    jmp     .L_scalar_loop

.L_scalar_done:
    # Store result to y[i]
    vmovsd  [rcx + r9*8], xmm0

    # Advance L pointer to next row
    add     rsi, r12

    # Increment i
    inc     r9
    jmp     .L_outer

.L_done:
    vzeroupper
    ret

	.size trmv, .-trmv
