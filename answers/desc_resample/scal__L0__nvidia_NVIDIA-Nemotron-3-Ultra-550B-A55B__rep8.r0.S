.text
.globl scal
.type scal, @function
.align 16
scal:
    # System V AMD64 ABI calling convention:
    # RDI = n (long)
    # XMM0 = a (double)
    # RSI = x (double*)

    # Broadcast scalar 'a' from XMM0 to all 4 lanes of YMM0 (AVX2)
    vbroadcastsd ymm0, xmm0

    # Copy loop counter to RCX
    mov rcx, rdi

    # If n < 4, skip vector loop
    cmp rcx, 4
    jl .L_scalar_loop

.L_vector_loop:
    # Load 4 doubles (unaligned, 32 bytes)
    vmovupd ymm1, [rsi]
    # Multiply packed doubles: ymm1 = ymm1 * ymm0
    vmulpd ymm1, ymm1, ymm0
    # Store 4 doubles (unaligned, 32 bytes)
    vmovupd [rsi], ymm1

    # Advance pointer by 32 bytes (4 elements)
    add rsi, 32
    # Decrease counter by 4
    sub rcx, 4
    # Continue while at least 4 elements remain
    cmp rcx, 4
    jge .L_vector_loop

    # Handle remaining 0-3 elements
    test rcx, rcx
    jz .L_done

.L_scalar_loop:
    # Load scalar double
    movsd xmm1, [rsi]
    # Multiply scalar double
    mulsd xmm1, xmm0
    # Store scalar double
    movsd [rsi], xmm1

    # Advance pointer by 8 bytes (1 element)
    add rsi, 8
    # Decrease counter
    dec rcx
    jnz .L_scalar_loop

.L_done:
    # Clear upper YMM state to avoid AVX-SSE transition penalties in caller
    vzeroupper
    ret

.size scal, .-scal
