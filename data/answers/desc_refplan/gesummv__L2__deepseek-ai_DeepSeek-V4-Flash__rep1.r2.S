    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    // rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    // xmm0 = alpha, xmm1 = beta

    // Save alpha and beta
    vmovapd %xmm0, %xmm10
    vmovapd %xmm1, %xmm11

    // Save callee-saved registers we'll use
    pushq %r12
    pushq %r13

    // rax = n & -4  (number of vectorizable columns)
    movq %rdi, %rax
    andq $-4, %rax

    // r10 = row index i, r11 = column index j
    xorl %r10d, %r10d

    // Compute stride in bytes per row (8 * n), store in r12
    leaq (,%rdi,8), %r12         // r12 = 8 * n

.Lrow_loop:
    cmpq %rdi, %r10
    jge .Ldone

    // Clear accumulators: ymm2 = A sum, ymm3 = B sum
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    // Set j = 0
    xorl %r11d, %r11d

    // Vector part: j from 0 to rax step 4
    cmpq %rax, %r11
    jge .Lscalar

.Lvector_loop:
    // Load x[j..j+3]
    vmovupd (%r8,%r11,8), %ymm4

    // A row[j..j+3] * x
    vmovupd (%rsi,%r11,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    // B row[j..j+3] * x
    vmovupd (%rdx,%r11,8), %ymm6
    vmulpd %ymm4, %ymm6, %ymm6
    vaddpd %ymm6, %ymm3, %ymm3

    addq $4, %r11
    cmpq %rax, %r11
    jl .Lvector_loop

.Lscalar:
    // Scalar part: j from rax to n-1
    cmpq %rdi, %r11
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
    movsd (%rsi,%r11,8), %xmm4
    mulsd (%r8,%r11,8), %xmm4
    vaddsd %xmm4, %xmm2, %xmm2

    // B[i][j] * x[j]
    movsd (%rdx,%r11,8), %xmm4
    mulsd (%r8,%r11,8), %xmm4
    vaddsd %xmm4, %xmm3, %xmm3

    incq %r11
    cmpq %rdi, %r11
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
    vmulsd %xmm2, %xmm10, %xmm4
    vmulsd %xmm3, %xmm11, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r9,%r10,8)

    // Move row pointers forward by 8*n
    addq %r12, %rsi
    addq %r12, %rdx

    incq %r10
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %r13
    popq %r12
    ret

    .size gesummv, .-gesummv
