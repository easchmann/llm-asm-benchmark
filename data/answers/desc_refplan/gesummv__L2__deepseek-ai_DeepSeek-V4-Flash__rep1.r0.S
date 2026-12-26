    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    // rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    // xmm0 = alpha, xmm1 = beta

    // Save alpha and beta (avoid modifying them)
    vmovapd %xmm0, %xmm6
    vmovapd %xmm1, %xmm7

    // rax = n & -4  (number of vectorizable columns)
    movq %rdi, %rax
    andq $-4, %rax

    // r10 = row index i
    xorl %r10d, %r10d

    // Compute stride in bytes per row (8 * n)
    leaq (,%rdi,8), %r11         // r11 = 8 * n

.Lrow_loop:
    cmpq %rdi, %r10
    jge .Ldone

    // Clear accumulators ymm2 (A sum), ymm3 (B sum)
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    // Set j = 0
    xorl %ecx, %ecx

    // Vector part: j from 0 to rax step 4
    cmpq %rax, %rcx
    jge .Lscalar

.Lvector_loop:
    // Load x[j..j+3]
    vmovupd (%r8,%rcx,8), %ymm4

    // A row[j..j+3]
    vmovupd (%rsi,%rcx,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    // B row[j..j+3]
    vmovupd (%rdx,%rcx,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3

    addq $4, %rcx
    cmpq %rax, %rcx
    jl .Lvector_loop

.Lscalar:
    // Reduce ymm2 and ymm3
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vmovddup %xmm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2   // xmm2[0] = A sum

    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vmovddup %xmm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3   // xmm3[0] = B sum

    // Save A sum to tmp[i]
    movq %r10, %r11             // temp for offset
    vmovsd %xmm2, (%rcx,%r11,8)

    // Compute y[i] = alpha * A + beta * B
    vmulsd %xmm2, %xmm6, %xmm4
    vmulsd %xmm3, %xmm7, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    movq %r10, %r11
    vmovsd %xmm4, (%r9,%r11,8)

    // Move row pointers forward by 8*n
    addq %r11, %rsi   // r11 still = 8*n
    addq %r11, %rdx

    incq %r10
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size gesummv, .-gesummv
