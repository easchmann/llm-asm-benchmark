#include <immintrin.h>

.text
.global axpy
.type axpy, @function

axpy:
    # System V AMD64 ABI calling convention:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double*)
    # rdx = y (double*)

    # Early exit if n <= 0 (though problem states n >= 1)
    testq %rdi, %rdi
    jle .Ldone

    # Broadcast scalar 'a' to all lanes of a YMM register
    vbroadcastsd %xmm0, %ymm0

    # Check for AVX2 support via CPUID would be needed in production code,
    # but per problem statement we may use AVX2.
    # We'll implement a version that processes 4 doubles per iteration (AVX2 256-bit)
    # and handles remainder with scalar code.

    # Calculate number of 4-element chunks
    movq %rdi, %rcx
    shrq $2, %rcx        # rcx = n / 4
    testq %rcx, %rcx
    jz .Lremainder       # If less than 4 elements, skip vector loop

    # Align pointers for vector loads/stores (optional but good practice)
    # We'll use unaligned loads/stores (vmovupd) to handle any alignment

.Lvector_loop:
    # Load 4 doubles from x (256-bit = 4 x double)
    vmovupd (%rsi), %ymm1

    # Multiply by a (broadcast in ymm0)
    vmulpd %ymm0, %ymm1, %ymm1

    # Load 4 doubles from y
    vmovupd (%rdx), %ymm2

    # Add: y = a*x + y
    vaddpd %ymm1, %ymm2, %ymm2

    # Store result back to y
    vmovupd %ymm2, (%rdx)

    # Advance pointers by 4 * 8 = 32 bytes
    addq $32, %rsi
    addq $32, %rdx

    decq %rcx
    jnz .Lvector_loop

.Lremainder:
    # Handle remaining 0-3 elements with scalar SSE2 code
    # Remainder count = n % 4
    andq $3, %rdi
    jz .Ldone

    # Use xmm registers for scalar (lower 64 bits of ymm0 still has 'a')
    vmovsd %xmm0, %xmm3   # xmm3 = a (scalar)

.Lscalar_loop:
    vmovsd (%rsi), %xmm1  # load x[i]
    vmulsd %xmm3, %xmm1, %xmm1  # a * x[i]
    vmovsd (%rdx), %xmm2  # load y[i]
    vaddsd %xmm1, %xmm2, %xmm2  # a*x[i] + y[i]
    vmovsd %xmm2, (%rdx)  # store y[i]

    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Lscalar_loop

.Ldone:
    # Upper 128 bits of YMM registers are already clean from vbroadcastsd/vmovsd
    # but good practice to zero upper state if we used AVX instructions without VZEROUPPER
    # However, since we only used VEX-encoded instructions and didn't mix with SSE,
    # and we're returning to caller who expects clean upper state per ABI,
    # we should execute vzeroupper.
    vzeroupper
    ret

.size axpy, .-axpy
