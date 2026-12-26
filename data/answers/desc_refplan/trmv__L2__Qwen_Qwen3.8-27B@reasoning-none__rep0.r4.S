	.text
	.globl trmv
	.type trmv, @function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # r8 = n, r9 = i (outer loop), r12 = stride (8*n)
    # r10 = i + 1, r11 = (i+1) & ~3
    # rax = pointer to current row element, rdx = pointer to current x element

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
    mov     rdx, rdx      # rdx already points to x

    # Vector part: process r11 elements in groups of 4
    test    r11, r11
    jz      .L_scalar_start

.L_vec_loop:
    # Load 4 doubles from L row
    vmovapd ymm1, (rax)
    # Load 4 doubles from x
    vmovapd ymm2, (rdx)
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
    # Get high 128 bits of ymm0 into xmm1
    vextractf128 xmm1, ymm0, 1   # xmm1 = [s2, s3]
    vmovdqu xmm0, [ymm0]         # xmm0 = [s0, s1]
    vaddpd  xmm0, xmm0, xmm1     # xmm0 = [s0+s2, s1+s3]
    
    # Now sum the two lanes
    vshufps xmm1, xmm0, xmm0, 1  # xmm1 = [s1+s3, s0+s2]
    vaddpd  xmm0, xmm0, xmm1     # xmm0 = [s0+s1+s2+s3, s0+s1+s2+s3]

    # Scalar part: process remaining elements
    # Number of scalar elements = r10 - (original r11)
    # We saved r10, so compute how many scalar elements remain
    # original r11 = (i+1) & ~3
    # r11 was modified in the vector loop, so we need to recompute
    mov     r11, r10
    and     r11, -4       # original_r11
    mov     r13, r10
    sub     r13, r11      # r13 = number of scalar elements

.L_scalar_loop:
    test    r13, r13
    je      .L_scalar_done

    # Load scalar L[i][j]
    vmovsd  xmm1, (rax)
    # Load scalar x[j] and multiply
    vmulsd  xmm1, xmm1, (rdx)
    # Add to accumulator
    vaddsd  xmm0, xmm0, xmm1

    # Advance pointers
    add     rax, 8
    add     rdx, 8
    dec     r13
    jmp     .L_scalar_loop

.L_scalar_done:
    # Store result to y[i]
    vmovsd  (rcx, r9, 8), xmm0

    # Advance L pointer to next row
    add     rsi, r12

    # Increment i
    inc     r9
    jmp     .L_outer

.L_done:
    vzeroupper
    ret

	.size trmv, .-trmv
