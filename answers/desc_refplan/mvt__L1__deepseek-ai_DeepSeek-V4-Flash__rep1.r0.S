.globl mvt
.text

mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    # All registers are caller-saved, so we don't need to preserve any.

    # Compute n & -4 for vector loop count
    mov %rdi, %rax
    and $-4, %rax          # rax = largest multiple of 4 <= n

    # Outer loop over rows i = 0 .. n-1
    xor %r10, %r10         # r10 = i (row index)
row_loop:
    cmp %rdi, %r10
    jge done

    # Broadcast y_2[i] into ymm3
    vbroadcastsd (%r8,%r10,8), %ymm3

    # Initialize vector accumulator for row dot product
    vxorpd %ymm2, %ymm2, %ymm2   # ymm2 = 0

    # Vector column loop j = 0 .. (rax-4) step 4
    xor %r11, %r11         # r11 = j (column index)
    cmp %rax, %r11
    jge vec_done

vec_loop:
    # Load A[i][j..j+3] into ymm4
    vmovupd (%r9,%r11,8), %ymm4

    # Load y_1[j..j+3] into ymm5
    vmovupd (%rcx,%r11,8), %ymm5

    # Compute A * y_1 for dot product
    vmulpd %ymm5, %ymm4, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # Update x2[j..j+3] += A * y_2[i]
    vmulpd %ymm3, %ymm4, %ymm5
    vmovupd (%rdx,%r11,8), %ymm0
    vaddpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r11,8)

    add $4, %r11
    cmp %rax, %r11
    jl vec_loop

vec_done:
    # Reduce ymm2 (4 lanes) to scalar sum
    vextractf128 $1, %ymm2, %xmm0
    vaddpd %xmm0, %xmm2, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Scalar tail loop for j = rax .. n-1
    cmp %rax, %rdi
    jle scalar_done

scalar_loop:
    # Load A[i][j]
    movsd (%r9,%r11,8), %xmm1
    # Load y_1[j]
    movsd (%rcx,%r11,8), %xmm4
    mulsd %xmm4, %xmm1
    addsd %xmm1, %xmm0

    # Update x2[j] += A[i][j] * y_2[i]
    movsd (%r9,%r11,8), %xmm1
    mulsd %xmm3, %xmm1
    addsd (%rdx,%r11,8), %xmm1
    movsd %xmm1, (%rdx,%r11,8)

    inc %r11
    cmp %rdi, %r11
    jl scalar_loop

scalar_done:
    # x1[i] += sum
    addsd (%rsi,%r10,8), %xmm0
    movsd %xmm0, (%rsi,%r10,8)

    # Advance row pointer to next row
    lea (%r9,%rdi,8), %r9

    inc %r10
    jmp row_loop

done:
    vzeroupper
    ret
