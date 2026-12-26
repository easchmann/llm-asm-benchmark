.section .text
.global axpy
.type axpy, @function

axpy:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double *)
    # rdx = y (double *)

    # Compute end of vector part: n rounded down to multiple of 4
    mov     rax, rdi
    and     rax, -4                 # rax = n & -4

    # Broadcast scalar a to all four lanes of ymm0
    vbroadcastsd ymm0, xmm0

    # Element index i = 0
    xor     rcx, rcx

# Vector loop: process 4 doubles per iteration (256-bit AVX)
.vector_loop:
    cmp     rcx, rax
    jge     .scalar_loop

    # Load x[i..i+3] (unaligned)
    vmovupd ymm1, [rsi + rcx*8]
    # Multiply by a
    vmulpd  ymm1, ymm1, ymm0
    # Add y[i..i+3] (unaligned)
    vaddpd  ymm1, ymm1, [rdx + rcx*8]
    # Store result to y[i..i+3] (unaligned)
    vmovupd [rdx + rcx*8], ymm1

    add     rcx, 4
    jmp     .vector_loop

# Scalar loop: process remaining 0..3 elements
.scalar_loop:
    cmp     rcx, rdi
    jge     .done

    # Load x[i]
    vmovsd  xmm1, [rsi + rcx*8]
    # Multiply by a (xmm0 still holds a)
    vmulsd  xmm1, xmm1, xmm0
    # Add y[i]
    vaddsd  xmm1, xmm1, [rdx + rcx*8]
    # Store y[i]
    vmovsd  [rdx + rcx*8], xmm1

    inc     rcx
    jmp     .scalar_loop

.done:
    # Clean up upper YMM state
    vzeroupper
    ret

.size axpy, .-axpy
