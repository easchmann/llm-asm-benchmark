.text
.globl axpy
.type axpy, @function
axpy:
    # System V AMD64 ABI calling convention:
    # rdi = n (long)
    # rsi = a (double) - passed in XMM1
    # rdx = x (const double *)
    # rcx = y (double *)

    testq %rdi, %rdi
    jle .Lreturn

    # Broadcast scalar 'a' (in XMM1) to all lanes of YMM0
    vbroadcastsd %xmm1, %ymm0

    # Check if we can use 256-bit (4 doubles) vectorized loop
    cmpq $4, %rdi
    jl .Lscalar_loop

    # Vectorized loop: process 4 doubles per iteration
    .align 16
.Lvector_loop:
    # Load 4 doubles from x
    vmovupd (%rdx), %ymm1
    # Load 4 doubles from y
    vmovupd (%rcx), %ymm2
    # FMA: ymm2 = a * x + y
    vfmadd231pd %ymm0, %ymm1, %ymm2
    # Store 4 doubles to y
    vmovupd %ymm2, (%rcx)

    # Advance pointers by 4 * 8 = 32 bytes
    addq $32, %rdx
    addq $32, %rcx
    subq $4, %rdi
    cmpq $4, %rdi
    jge .Lvector_loop

    # Process remaining 1-3 elements
    testq %rdi, %rdi
    je .Lreturn

.Lscalar_loop:
    # Process one double at a time using scalar SSE2
    movsd (%rdx), %xmm1       # Load x[i]
    mulsd %xmm0, %xmm1        # Multiply by a (xmm0 holds a in low 64 bits)
    addsd (%rcx), %xmm1       # Add y[i]
    movsd %xmm1, (%rcx)       # Store result to y[i]

    addq $8, %rdx
    addq $8, %rcx
    decq %rdi
    jne .Lscalar_loop

.Lreturn:
    vzeroupper                # Clean up YMM state for ABI compliance
    ret

.size axpy, .-axpy
