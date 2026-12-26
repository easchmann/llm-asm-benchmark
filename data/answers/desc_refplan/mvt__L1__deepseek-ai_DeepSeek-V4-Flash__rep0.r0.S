    .text
    .globl mvt
    .type mvt, @function

mvt:
    # System V: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A

    # Compute rax = n & -4 (largest multiple of 4 <= n)
    movq %rdi, %rax
    andq $-4, %rax

    # r11 = 0 (used as loop index for j in scalar part)
    xorq %r11, %r11

    # r10 = row index i
    xorq %r10, %r10

.Lrow_loop:
    cmpq %rdi, %r10
    jge .Ldone

    # ymm2 = 0.0 (dot accumulator for row i)
    vxorpd %ymm2, %ymm2, %ymm2

    # Broadcast y_2[i] into ymm3
    vbroadcastsd (%r8, %r10, 8), %ymm3

    # Pointer to current row: r9 is the row pointer, keeps updated at end
    # For vector part, use r9 as row_ptr current start

    # vector part: j = 0 .. rax-1 step 4
    xorq %r11, %r11

.Lvec_loop:
    cmpq %rax, %r11
    jge .Lvec_done

    # Load A[i][j..j+3] into ymm4
    vmovupd (%r9, %r11, 8), %ymm4

    # ymm5 = y_1[j..j+3]
    vmovupd (%rcx, %r11, 8), %ymm5

    # ymm2 += ymm4 * ymm5
    vmulpd %ymm5, %ymm4, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # Update x2[j..j+3] += A[i][j..j+3] * y_2[i]
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd (%rdx, %r11, 8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx, %r11, 8)

    addq $4, %r11
    jmp .Lvec_loop

.Lvec_done:
    # Reduce ymm2 to scalar sum into xmm0
    vextractf128 $1, %ymm2, %xmm0
    vaddpd %xmm0, %xmm2, %xmm0   # now xmm0 = sum of lower+upper lanes of ymm2
    vhaddpd %xmm0, %xmm0, %xmm0  # horizontal add: low+high
    vmovq %xmm0, %xmm1
    # scalar part from j=rax to n-1 (r11 = rax already if vector done)
.Lscalar_loop:
    cmpq %rdi, %r11
    jge .Lscalar_done

    # A[i][j] load
    movsd (%r9, %r11, 8), %xmm4
    # y_1[j]
    movsd (%rcx, %r11, 8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm0

    # x2[j] += A[i][j] * y_2[i]
    movsd (%rdx, %r11, 8), %xmm5
    mulsd %xmm4, %xmm3   # ymm3 already broadcast y_2[i], use its low scalar
    # but we only need the scalar; extract from ymm3
    vmovq %xmm3, %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, (%rdx, %r11, 8)

    incq %r11
    jmp .Lscalar_loop

.Lscalar_done:
    # x1[i] += sum (in xmm0)
    addsd (%rsi, %r10, 8), %xmm0
    movsd %xmm0, (%rsi, %r10, 8)

    # Advance row pointer r9 by n*8 bytes
    leaq (%r9, %rdi, 8), %r9

    incq %r10
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    ret

.size mvt, .-mvt
