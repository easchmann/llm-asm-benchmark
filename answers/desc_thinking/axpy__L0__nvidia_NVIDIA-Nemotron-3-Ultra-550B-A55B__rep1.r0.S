.file "axpy.S"
.text
.globl axpy
.type axpy, @function
axpy:
    # RDI = n (long)
    # XMM0 = a (double)
    # RSI = x (const double *)
    # RDX = y (double *)

    # Broadcast scalar 'a' to all 4 lanes of YMM0
    vbroadcastsd    %xmm0, %ymm0

    # Vector loop: process 4 doubles per iteration (256-bit / 64-bit = 4)
    mov     %rdi, %rcx        # Copy n to RCX
    shr     $2, %rcx          # RCX = n / 4
    jz      .Lremainder       # If n < 4, skip vector loop

.Lvector_loop:
    # Load 4 elements from x
    vmovupd (%rsi), %ymm1
    # Load 4 elements from y
    vmovupd (%rdx), %ymm2

    # ymm1 = a * x
    vmulpd  %ymm0, %ymm1, %ymm1

    # ymm1 = a*x + y
    vaddpd  %ymm2, %ymm1, %ymm1

    # Store result to y
    vmovupd %ymm1, (%rdx)

    # Advance pointers by 32 bytes (4 * 8)
    add     $32, %rsi
    add     $32, %rdx

    # Decrement counter and loop
    dec     %rcx
    jnz     .Lvector_loop

.Lremainder:
    # Handle remaining 0-3 elements using scalar instructions
    and     $3, %rdi          # RDI = n % 4
    jz      .Ldone

    mov     %rdi, %rcx        # Remainder count to RCX

.Lscalar_loop:
    # Load scalar x
    vmovsd  (%rsi), %xmm1
    # Multiply by a (low 64 bits of XMM0)
    vmulsd  %xmm0, %xmm1, %xmm1
    # Add y
    vaddsd  (%rdx), %xmm1, %xmm1
    # Store result
    vmovsd  %xmm1, (%rdx)

    # Advance pointers by 8 bytes
    add     $8, %rsi
    add     $8, %rdx

    dec     %rcx
    jnz     .Lscalar_loop

.Ldone:
    # Clear upper YMM state to avoid AVX-SSE transition penalties
    vzeroupper
    ret

.size axpy, .-axpy
