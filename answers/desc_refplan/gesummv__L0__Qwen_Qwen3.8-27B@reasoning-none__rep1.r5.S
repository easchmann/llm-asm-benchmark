    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    # On entry:
    #   rdi = n
    #   rsi = A
    #   rdx = B
    #   rcx = tmp
    #   r8  = x
    #   r9  = y
    #   xmm0 = alpha
    #   xmm1 = beta

    # Save alpha and beta
    mov     xmm6, xmm0
    mov     xmm7, xmm1

    # Compute 8*n into r12 for row advancement
    mov     r12, rdi
    shl     r12, 3

    # Compute vector loop limit: rax = n & -4
    mov     rax, rdi
    and     rax, -4

    # r10 = row index i
    xor     r10d, r10d

.Louter:
    # rsi -> A[i][0], rdx -> B[i][0]

    # Clear accumulators for A*dot and B*dot
    vpxor   ymm2, ymm2, ymm2
    vpxor   ymm3, ymm3, ymm3

    # Column index for vector part
    xor     r11d, r11d

.Lvec_loop:
    cmp     r11, rax
    jge     .Lvec_done

    # Load x[j..j+3]
    vmovupd ymm4, (r8, r11, 8)

    # Load A[i][j..j+3], multiply, add to ymm2
    vmovupd ymm5, (rsi, r11, 8)
    vmulpd  ymm5, ymm5, ymm4
    vaddpd  ymm2, ymm2, ymm5

    # Load B[i][j..j+3], multiply, add to ymm3
    vmovupd ymm5, (rdx, r11, 8)
    vmulpd  ymm5, ymm5, ymm4
    vaddpd  ymm3, ymm3, ymm5

    add     r11, 4
    jmp     .Lvec_loop

.Lvec_done:
    # Reduce ymm2 (4 doubles) to a single scalar in xmm2
    # Move upper half to xmm5, add to lower half
    vmovhpd xmm5, ymm2
    vaddpd  xmm5, xmm2, xmm5
    # Now xmm5 has [elem0+elem2, elem1+elem3]
    # Shuffle to get [elem1+elem3, elem1+elem3]
    vshufpd xmm4, xmm5, xmm5, 1
    vaddpd  xmm2, xmm5, xmm4

    # Reduce ymm3 (4 doubles) to a single scalar in xmm3
    vmovhpd xmm5, ymm3
    vaddpd  xmm5, xmm3, xmm5
    vshufpd xmm4, xmm5, xmm5, 1
    vaddpd  xmm3, xmm5, xmm4

    # Scalar tail: process remaining columns from rax to n-1
.Lscalar_loop:
    cmp     r11, rdi
    jge     .Lscalar_done

    vmovsd  xmm4, (r8, r11, 8)

    vmovsd  xmm5, (rsi, r11, 8)
    vmulsd  xmm5, xmm5, xmm4
    vaddsd  xmm2, xmm2, xmm5

    vmovsd  xmm5, (rdx, r11, 8)
    vmulsd  xmm5, xmm5, xmm4
    vaddsd  xmm3, xmm3, xmm5

    inc     r11
    jmp     .Lscalar_loop

.Lscalar_done:
    # Write tmp[i] = A-dot sum
    vmovsd  (rcx, r10, 8), xmm2

    # Compute y[i] = alpha * A-dot + beta * B-dot
    vmulsd  xmm4, xmm6, xmm2
    vmulsd  xmm5, xmm7, xmm3
    vaddsd  xmm4, xmm4, xmm5
    vmovsd  (r9, r10, 8), xmm4

    # Advance to next row
    inc     r10
    add     rsi, r12
    add     rdx, r12

    cmp     r10, rdi
    jl      .Louter

    vzeroupper
    ret

    .size gesummv, .-gesummv
