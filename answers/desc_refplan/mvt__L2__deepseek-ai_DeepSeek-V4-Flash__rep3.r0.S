    .text
    .globl mvt
    .type mvt, @function

mvt:
    # Save callee-saved registers if used
    pushq %rbp
    movq %rsp, %rbp

    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

    # Compute n & -4 (number of columns to process in SIMD)
    movq %rdi, %rax
    andq $-4, %rax                 # rax = n & ~3

    # Row loop counter (i) in r10
    xorl %r10d, %r10d              # i = 0

.row_loop:
    # Check if i >= n
    cmpq %rdi, %r10
    jge .done

    # Broadcast y_2[i] into ymm3
    vbroadcastsd (%r8,%r10,8), %ymm3

    # Clear ymm2 for dot product accumulation
    vxorpd %ymm2, %ymm2, %ymm2

    # Current row pointer = A + i*n   (we'll keep it in r11)
    movq %r9, %r11                 # r11 = pointer to start of row i

    # Column index j in r12 (use r12 as loop counter, preserve rdi)
    xorl %r12d, %r12d              # j = 0

    # Vector loop: while j < rax
.cmp_vec:
    cmpq %rax, %r12
    jge .scalar_loop

    # Load A[i][j..j+3] into ymm4
    vmovupd (%r11,%r12,8), %ymm4

    # Multiply A[i][j..j+3] * y_1[j..j+3] and add to ymm2
    vmovupd (%rcx,%r12,8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # Update x2[j..j+3] += A[i][j..j+3] * y_2[i]
    vmovupd (%rdx,%r12,8), %ymm5
    vmulpd %ymm3, %ymm4, %ymm4
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx,%r12,8)

    # j += 4
    addq $4, %r12
    jmp .cmp_vec

.scalar_loop:
    # Scalar loop: while j < n
    cmpq %rdi, %r12
    jge .finish_row

    # Load A[i][j]
    movsd (%r11,%r12,8), %xmm4

    # sum += A[i][j] * y_1[j]
    movsd (%rcx,%r12,8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2            # note: xmm2 is low part of ymm2, but we only use scalar sum here

    # x2[j] += A[i][j] * y_2[i]
    movsd (%rdx,%r12,8), %xmm6
    movsd %xmm3, %xmm7            # extract y_2[i] from broadcast
    # We need scalar multiply of A[i][j] * y_2[i], add to x2[j]
    mulsd %xmm4, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, (%rdx,%r12,8)

    # ++j
    incq %r12
    jmp .scalar_loop

.finish_row:
    # Reduce ymm2 (four doubles) to scalar sum into xmm0
    vhaddpd %ymm2, %ymm2, %ymm2   # ymm2 = [a+b, c+d, ...]  
    vperm2f128 $1, %ymm2, %ymm2, %ymm4   # ymm4 = high 128 bits
    vaddpd %ymm4, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm0   # get low 128 bits (result is in low 64 bits)

    # x1[i] += sum
    addsd (%rsi,%r10,8), %xmm0
    movsd %xmm0, (%rsi,%r10,8)

    # Advance row pointer by n*8 bytes
    leaq (%r9,%rdi,8), %r9

    # i++
    incq %r10
    jmp .row_loop

.done:
    vzeroupper
    leave
    ret
    .size mvt, .-mvt
