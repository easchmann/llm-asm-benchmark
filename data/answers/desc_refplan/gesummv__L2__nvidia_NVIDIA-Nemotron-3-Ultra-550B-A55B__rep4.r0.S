.text
.globl gesummv
.type gesummv, @function
gesummv:
    # Arguments (System V AMD64 ABI):
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    # Compute vector loop limit: n_vec = n & -4
    mov     rax, rdi
    and     rax, -4

    # Row index i = 0
    xor     r10, r10

.outer_loop:
    cmp     r10, rdi
    jge     .done

    # Clear accumulators for A*x and B*x
    vxorpd  ymm2, ymm2, ymm2
    vxorpd  ymm3, ymm3, ymm3

    # Column index j = 0
    xor     r11, r11

.vector_loop:
    cmp     r11, rax
    jge     .vector_done

    # Load 4 elements of x
    vmovupd ymm4, (%r8,%r11,8)

    # A row segment * x
    vmovupd ymm5, (%rsi,%r11,8)
    vmulpd  ymm5, ymm5, ymm4
    vaddpd  ymm2, ymm2, ymm5

    # B row segment * x
    vmovupd ymm5, (%rdx,%r11,8)
    vmulpd  ymm5, ymm5, ymm4
    vaddpd  ymm3, ymm3, ymm5

    add     r11, 4
    jmp     .vector_loop

.vector_done:
    # Horizontal reduction of ymm2 (A accumulator) -> xmm2[0]
    vextractf128 $1, ymm2, xmm4
    vaddpd  xmm2, xmm2, xmm4
    vhaddpd xmm2, xmm2, xmm2

    # Horizontal reduction of ymm3 (B accumulator) -> xmm3[0]
    vextractf128 $1, ymm3, xmm4
    vaddpd  xmm3, xmm3, xmm4
    vhaddpd xmm3, xmm3, xmm3

.scalar_loop:
    cmp     r11, rdi
    jge     .scalar_done

    # Load x[j]
    vmovsd  xmm4, (%r8,%r11,8)

    # A[i][j] * x[j]
    vmovsd  xmm5, (%rsi,%r11,8)
    vmulsd  xmm5, xmm5, xmm4
    vaddsd  xmm2, xmm2, xmm5

    # B[i][j] * x[j]
    vmovsd  xmm5, (%rdx,%r11,8)
    vmulsd  xmm5, xmm5, xmm4
    vaddsd  xmm3, xmm3, xmm5

    inc     r11
    jmp     .scalar_loop

.scalar_done:
    # tmp[i] = A_sum
    vmovsd  (%rcx,%r10,8), xmm2

    # y[i] = alpha * A_sum + beta * B_sum
    vmulsd  xmm2, xmm0, xmm2
    vmulsd  xmm3, xmm1, xmm3
    vaddsd  xmm2, xmm2, xmm3
    vmovsd  (%r9,%r10,8), xmm2

    # Advance row pointers by n * sizeof(double) = n * 8
    lea     rsi, (%rsi,%rdi,8)
    lea     rdx, (%rdx,%rdi,8)

    inc     r10
    jmp     .outer_loop

.done:
    vzeroupper
    ret

.size gesummv, .-gesummv
