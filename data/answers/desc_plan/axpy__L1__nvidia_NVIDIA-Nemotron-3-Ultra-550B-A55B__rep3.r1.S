.globl axpy
.type axpy, @function
axpy:
    # Broadcast scalar 'a' (in %xmm0) to all four lanes of %ymm0
    vbroadcastsd %xmm0, %ymm0

    # %rdi = n (argument 1)
    # Compute vector loop count (n/4) and remainder (n%4)
    mov %rdi, %rax            # %rax = n
    mov %rax, %rcx
    shr $2, %rcx              # %rcx = n / 4  (number of 256-bit iterations)
    and $3, %rdi              # %rdi = n % 4  (remainder, 0..3)
    xor %r8, %r8              # %r8 = byte offset from base pointers

    # Vector loop: process 4 doubles per iteration
    test %rcx, %rcx
    jz .scalar_loop

.vector_loop:
    vmovupd (%rsi,%r8), %ymm1     # load x[i..i+3]
    vmovupd (%rdx,%r8), %ymm2     # load y[i..i+3]
    vmulpd %ymm0, %ymm1, %ymm1    # %ymm1 = x * a
    vaddpd %ymm1, %ymm2, %ymm2    # %ymm2 = y + x*a
    vmovupd %ymm2, (%rdx,%r8)     # store result to y
    add $32, %r8                  # advance by 4*8 bytes
    dec %rcx
    jnz .vector_loop

# Scalar loop: process remaining 0..3 elements
.scalar_loop:
    test %rdi, %rdi
    jz .done

.scalar_iter:
    vmovsd (%rsi,%r8), %xmm1      # load x[i]
    vmovsd (%rdx,%r8), %xmm2      # load y[i]
    vmulsd %xmm0, %xmm1, %xmm1    # %xmm1 = x[i] * a
    vaddsd %xmm1, %xmm2, %xmm2    # %xmm2 = y[i] + x[i]*a
    vmovsd %xmm2, (%rdx,%r8)      # store result
    add $8, %r8
    dec %rdi
    jnz .scalar_iter

.done:
    vzeroupper                    # avoid AVX->SSE transition penalty
    ret

.size axpy, .-axpy
