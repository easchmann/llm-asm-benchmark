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
    vbroadcastsd %ymm0, %xmm0
    vmovapd      %xmm0, %xmm1

    movq    %rdi, %rcx          # rcx = loop counter
    movq    %rdx, %rdi          # rdi = y (destination)

    # Check if we have at least 4 elements to utilize AVX
    cmpl    $4, %ecx
    jl      L_scalar

L_avx_loop:
    vmovupd     (%rsi), %ymm2   # Load 4 doubles from x
    vmovupd     (%rdi), %ymm3   # Load 4 doubles from y
    vfmadd231pd %ymm0, %ymm2, %ymm3 # y = y + x * a
    vmovupd     %ymm3, (%rdi)   # Store result to y

    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rcx
    cmpl    $4, %ecx
    jge     L_avx_loop

    # Check if any elements remain
    testq   %rcx, %rcx
    jz      L_done

L_scalar:
    vmovsd      (%rsi), %xmm2   # Load x[i]
    vmovsd      (%rdi), %xmm3   # Load y[i]
    vfmadd231sd %xmm1, %xmm2, %xmm3 # y[i] = y[i] + x[i] * a
    vmovsd      %xmm3, (%rdi)   # Store y[i]

    addq    $8, %rsi
    addq    $8, %rdi
    subq    $1, %rcx
    jnz     L_scalar

L_done:
    vzeroupper                  # Clear upper bits of YMM registers
    ret
    .size axpy, .-axpy
