    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    // rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    // xmm0 = alpha, xmm1 = beta

    // Save alpha and beta in caller-saved registers (xmm8, xmm9 are caller-saved)
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    // rax = n & -4  (number of vectorizable columns)
    movq %rdi, %rax
    andq $-4, %rax

    // r10 = row index i (caller-saved)
    xorl %r10d, %r10d

    // Compute stride in bytes per row (8 * n), store in r11 (caller-saved)
    leaq (,%rdi,8), %r11         // r11 = 8 * n

.Lrow_loop:
    cmpq %rdi, %r10
    jge .Ldone

    // Clear accumulators: ymm2 = A sum, ymm3 = B sum
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    // Set j = 0 (use r12 or another caller-saved register)
    xorl %r12d, %r12d

    // Vector part: j from 0 to rax step 4
.Lvector_loop:
    cmpq %rax, %r12
    jge .Lscalar

    // Load x[j..j+3]
    vmovupd (%r8,%r12,8), %ymm4

    // A row[j..j+3] * x
    vmovupd (%rsi,%r12,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    // B row[j..j+3] * x
    vmovupd (%rdx,%r12,8), %ymm6
    vmulpd %ymm4, %ymm6, %ymm6
    vaddpd %ymm6, %ymm3, %ymm3

    addq $4, %r12
    jmp .Lvector_loop

.Lscalar:
    // Scalar part: j from rax to n-1
    cmpq %rdi, %r12
    jge .Lreduce

    // Extract scalar sums from vector accumulators first
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vmovddup %xmm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2   // xmm2[0] = A partial sum
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vmovddup %xmm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3   // xmm3[0] = B partial sum

    // Now do scalar additions
.Lscalar_loop:
    // A[i][j] * x[j]
    movsd (%rsi,%r12,8), %xmm4
    mulsd (%r8,%r12,8), %xmm4
    vaddsd %xmm4, %xmm2, %xmm2

    // B[i][j] * x[j]
    movsd (%rdx,%r12,8), %xmm4
    mulsd (%r8,%r12,8), %xmm4
    vaddsd %xmm4, %xmm3, %xmm3

    incq %r12
    cmpq %rdi, %r12
    jl .Lscalar_loop
    jmp .Lstore

.Lreduce:
    // Reduce ymm2 and ymm3 to scalars
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vmovddup %xmm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2   // xmm2[0] = A sum

    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vmovddup %xmm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3   // xmm3[0] = B sum

.Lstore:
    // tmp[i] = A sum
    vmovsd %xmm2, (%rcx,%r10,8)

    // y[i] = alpha * A + beta * B
    vmulsd %xmm2, %xmm8, %xmm4
    vmulsd %xmm3, %xmm9, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r9,%r10,8)

    // Move row pointers forward by 8*n
    addq %r11, %rsi
    addq %r11, %rdx

    incq %r10
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size gesummv, .-gesummv
