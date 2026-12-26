.globl axpy
.type axpy, @function
axpy:
    # Broadcast scalar 'a' (in xmm0) to all four lanes of ymm0
    vbroadcastsd ymm0, xmm0

    # rdi = n (argument 1)
    # Compute vector loop count (n/4) and remainder (n%4)
    mov     rax, rdi            # rax = n
    mov     rcx, rax
    shr     rcx, 2              # rcx = n / 4  (number of 256-bit iterations)
    and     rdi, 3              # rdi = n % 4  (remainder, 0..3)
    xor     r8, r8              # r8 = byte offset from base pointers

    # Vector loop: process 4 doubles per iteration
    test    rcx, rcx
    jz      .scalar_loop

.vector_loop:
    vmovupd ymm1, (%rsi,%r8)    # load x[i..i+3]
    vmovupd ymm2, (%rdx,%r8)    # load y[i..i+3]
    vmulpd  ymm1, ymm1, ymm0    # ymm1 = x * a
    vaddpd  ymm2, ymm2, ymm1    # ymm2 = y + x*a
    vmovupd (%rdx,%r8), ymm2    # store result to y
    add     r8, 32              # advance by 4*8 bytes
    dec     rcx
    jnz     .vector_loop

# Scalar loop: process remaining 0..3 elements
.scalar_loop:
    test    rdi, rdi
    jz      .done

.scalar_iter:
    vmovsd  xmm1, (%rsi,%r8)    # load x[i]
    vmovsd  xmm2, (%rdx,%r8)    # load y[i]
    vmulsd  xmm1, xmm1, xmm0    # xmm1 = x[i] * a
    vaddsd  xmm2, xmm2, xmm1    # xmm2 = y[i] + x[i]*a
    vmovsd  (%rdx,%r8), xmm2    # store result
    add     r8, 8
    dec     rdi
    jnz     .scalar_iter

.done:
    vzeroupper                  # avoid AVX->SSE transition penalty
    ret

.size axpy, .-axpy
