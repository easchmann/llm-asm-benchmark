.code64
.text
.globl gesummv
.type gesummv, @function
gesummv:
    # Arguments (System V AMD64 ABI):
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    # Compute vector loop limit: n_vec = n & -4
    mov     %rdi, %rax
    and     $-4, %rax

    # Row index i = 0
    xor     %r10, %r10

.outer_loop:
    cmp     %rdi, %r10
    jge     .done

    # Clear accumulators for A*x and B*x
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Column index j = 0
    xor     %r11, %r11

.vector_loop:
    cmp     %rax, %r11
    jge     .vector_done

    # Load 4 elements of x
    vmovupd (%r8,%r11,8), %ymm4

    # A row segment * x
    vmovupd (%rsi,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # B row segment * x
    vmovupd (%rdx,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    add     $4, %r11
    jmp     .vector_loop

.vector_done:
    # Horizontal reduction of ymm2 (A accumulator) -> xmm2[0]
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    # Horizontal reduction of ymm3 (B accumulator) -> xmm3[0]
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

.scalar_loop:
    cmp     %rdi, %r11
    jge     .scalar_done

    # Load x[j]
    vmovsd  (%r8,%r11,8), %xmm4

    # A[i][j] * x[j]
    vmovsd  (%rsi,%r11,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    # B[i][j] * x[j]
    vmovsd  (%rdx,%r11,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    inc     %r11
    jmp     .scalar_loop

.scalar_done:
    # tmp[i] = A_sum
    vmovsd  %xmm2, (%rcx,%r10,8)

    # y[i] = alpha * A_sum + beta * B_sum
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)

    # Advance row pointers by n * sizeof(double) = n * 8
    lea     (%rsi,%rdi,8), %rsi
    lea     (%rdx,%rdi,8), %rdx

    inc     %r10
    jmp     .outer_loop

.done:
    vzeroupper
    ret

.size gesummv, .-gesummv
