    .text
    .globl axpy
    .type  axpy, @function
axpy:
    # Arguments (System V AMD64):
    # rdi = n
    # xmm0 = a
    # rsi = x
    # rdx = y

    # Broadcast scalar 'a' to all elements of ymm0 and xmm1
    vbroadcastsd ymm0, xmm0
    vmovapd      xmm1, xmm0

    mov     rcx, rdi            # rcx = loop counter
    mov     rdi, rdx            # rdi = y (destination)

    # Check if we have at least 4 elements to utilize AVX
    cmp     rcx, 4
    jl      .L_scalar

.L_avx_loop:
    vmovupd     ymm2, [rsi]     # Load 4 doubles from x
    vmovupd     ymm3, [rdi]     # Load 4 doubles from y
    vfmadd231pd ymm3, ymm2, ymm0 # y = y + x * a
    vmovupd     [rdi], ymm3     # Store result to y

    add     rsi, 32
    add     rdi, 32
    sub     rcx, 4
    cmp     rcx, 4
    jge     .L_avx_loop

    # Check if any elements remain
    test    rcx, rcx
    jz      .L_done

.L_scalar:
    vmovsd      xmm2, [rsi]     # Load x[i]
    vmovsd      xmm3, [rdi]     # Load y[i]
    vfmadd231sd xmm3, xmm2, xmm1 # y[i] = y[i] + x[i] * a
    vmovsd      [rdi], xmm3     # Store y[i]

    add     rsi, 8
    add     rdi, 8
    dec     rcx
    jnz     .L_scalar

.L_done:
    vzeroupper                  # Clear upper bits of YMM registers
    ret
    .size axpy, .-axpy
