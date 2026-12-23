.section .text
.globl scal
.type scal, @function
.align 16
scal:
    # System V AMD64 ABI calling convention:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double *)

    # Broadcast scalar 'a' to all lanes of vector registers
    vbroadcastsd %xmm0, %ymm1    # AVX2: ymm1 = [a, a, a, a]
    vbroadcastsd %xmm0, %xmm1    # AVX:  xmm1 = [a, a]

    # Check if we have at least 4 elements for AVX2 loop
    cmpq $3, %rdi
    jbe .L_sse_check

.L_avx2_loop:
    # Process 4 doubles (32 bytes)
    vmulpd (%rsi), %ymm1, %ymm0
    vmovupd %ymm0, (%rsi)
    addq $32, %rsi
    subq $4, %rdi
    cmpq $3, %rdi
    ja .L_avx2_loop

.L_sse_check:
    # Check if we have at least 2 elements for SSE loop
    cmpq $1, %rdi
    jbe .L_scalar_check

.L_sse_loop:
    # Process 2 doubles (16 bytes)
    vmulpd (%rsi), %xmm1, %xmm0
    vmovupd %xmm0, (%rsi)
    addq $16, %rsi
    subq $2, %rdi
    cmpq $1, %rdi
    ja .L_sse_loop

.L_scalar_check:
    # Process final element if n is odd
    testq %rdi, %rdi
    jz .L_done

.L_scalar_loop:
    mulsd (%rsi), %xmm0
    movsd %xmm0, (%rsi)

.L_done:
    # Clear upper YMM state to avoid AVX-SSE transition penalties in caller
    vzeroupper
    ret

.size scal, .-scal
