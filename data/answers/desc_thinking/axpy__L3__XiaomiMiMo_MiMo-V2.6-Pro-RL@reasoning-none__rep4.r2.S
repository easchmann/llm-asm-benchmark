    .text
    .globl axpy
    .type  axpy, @function
axpy:
    # Arguments (System V AMD64):
    # rdi = n
    # xmm0 = a
    # rsi = x
    # rdx = y

    # Broadcast scalar 'a' to all 4 elements of xmm1 (using scalar op)
    # vmovddup duplicates xmm0[0] to xmm1[0] and xmm1[1]
    # vinsertf128 or vpermpd to get all 4 elements
    # Simpler: use vunpcklpd / shuffle within xmm, then broadcast to ymm
    
    # Approach: broadcast a into xmm1[0], then use vinsertf128 to fill ymm
    # Actually simplest: vpermilpd + vperm2f128 or just vbroadcastsd from memory
    # But we have 'a' in xmm0 already, so let's broadcast it.
    
    # Use vpermilpd to get a into both halves of xmm, then vperm2f128 or vinsertf128
    # to fill upper ymm from lower xmm.
    
    vmovddup    %xmm0, %xmm1        # xmm1 = [a, a]
    vinsertf128 $1, %xmm1, %ymm1, %ymm1  # ymm1 = [a, a, a, a]  (broadcast to full ymm)

    movq    %rdi, %rcx          # rcx = loop counter
    movq    %rdx, %rdi          # rdi = y (destination)

    # Check if we have at least 4 elements to utilize AVX
    cmpq    $4, %rcx
    jl      L_scalar

L_avx_loop:
    vmovupd     (%rsi), %ymm2   # Load 4 doubles from x
    vmovupd     (%rdi), %ymm3   # Load 4 doubles from y
    vmulpd      %ymm1, %ymm2, %ymm2   # x * a
    vaddpd      %ymm3, %ymm2, %ymm3   # y + (x * a)
    vmovupd     %ymm3, (%rdi)   # Store result to y

    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     L_avx_loop

    # Check if any elements remain
    testq   %rcx, %rcx
    jz      L_done

L_scalar:
    vmovddup    %xmm0, %xmm1    # xmm1 = [a, a] (reuse)
    vmovsd      (%rsi), %xmm2   # Load x[i]
    vmovsd      (%rdi), %xmm3   # Load y[i]
    vmulsd      %xmm1, %xmm2, %xmm2   # x[i] * a
    vaddsd      %xmm3, %xmm2, %xmm3   # y[i] + x[i]*a
    vmovsd      %xmm3, (%rdi)   # Store y[i]

    addq    $8, %rsi
    addq    $8, %rdi
    subq    $1, %rcx
    jnz     L_scalar

L_done:
    vzeroupper                  # Clear upper bits of YMM registers
    ret
    .size axpy, .-axpy
