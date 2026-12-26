.text
.globl axpy
.type axpy, @function
axpy:
    # System V AMD64 ABI calling convention:
    # rdi = n (long)
    # xmm0 = a (double)  <- FIXED: was xmm1
    # rsi = x (const double *)
    # rdx = y (double *)

    testq %rdi, %rdi
    jle .Lreturn

    # Broadcast scalar 'a' (in XMM0) to all lanes of YMM0
    vbroadcastsd %xmm0, %ymm0

    # Check if we can use 256-bit (4 doubles) vectorized loop
    cmpq $4, %rdi
    jl .Lscalar_loop

    # Vectorized loop: process 4 doubles per iteration
    .align 16
.Lvector_loop:
    # Load 4 doubles from x (rsi)
    vmovupd (%rsi), %ymm1
    # Load 4 doubles from y (rdx)
    vmovupd (%rdx), %ymm2
    # FMA: ymm2 = a * x + y  (ymm0 = a, ymm1 = x, ymm2 = y)
    vfmadd231pd %ymm0, %ymm1, %ymm2
    # Store 4 doubles to y (rdx)
    vmovupd %ymm2, (%rdx)

    # Advance pointers by 4 * 8 = 32 bytes
    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rdi
    cmpq $4, %rdi
    jge .Lvector_loop

    # Process remaining 1-3 elements
    testq %rdi, %rdi
    je .Lreturn

.Lscalar_loop:
    # Process one double at a time using scalar SSE2
    # xmm0 holds 'a' in low 64 bits (from vbroadcastsd)
    movsd (%rsi), %xmm1       # Load x[i]
    mulsd %xmm0, %xmm1        # Multiply by a
    addsd (%rdx), %xmm1       # Add y[i]
    movsd %xmm1, (%rdx)       # Store result to y[i]

    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jne .Lscalar_loop

.Lreturn:
    vzeroupper                # Clean up YMM state for ABI compliance
    ret

.size axpy, .-axpy
