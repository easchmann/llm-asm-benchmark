.text
.globl axpy
.type axpy, @function
axpy:
    # Registers on entry (System V AMD64 ABI):
    # RDI = n (long)
    # XMM0 = a (double)
    # RSI = x (const double *)
    # RDX = y (double *)

    # Setup vector loop counter (RCX = n / 4) and remainder (RDI = n % 4)
    movq    %rdi, %rcx          # Copy n to RCX
    shrq    $2, %rcx            # RCX = n / 4 (vector iterations)
    andq    $3, %rdi            # RDI = n % 4 (scalar remainder)

    # Broadcast scalar 'a' to all 4 lanes of YMM0
    vbroadcastsd %xmm0, %ymm0

    # Vector loop: process 4 doubles per iteration (AVX2 256-bit)
    testq   %rcx, %rcx
    jz      .Lscalar_loop       # Skip if n < 4

.Lvector_loop:
    vmovupd (%rsi), %ymm1       # Load 4 doubles from x (unaligned)
    vmovupd (%rdx), %ymm2       # Load 4 doubles from y (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1 # YMM1 = a * x
    vaddpd  %ymm2, %ymm1, %ymm1 # YMM1 += y
    vmovupd %ymm1, (%rdx)       # Store result to y (unaligned)

    addq    $32, %rsi           # Advance x pointer by 4*8 bytes
    addq    $32, %rdx           # Advance y pointer by 4*8 bytes
    decq    %rcx
    jnz     .Lvector_loop

    # Scalar loop: process remaining 0-3 doubles (SSE2)
.Lscalar_loop:
    testq   %rdi, %rdi
    jz      .Ldone

.Lscalar_loop_body:
    movsd   (%rsi), %xmm1       # Load x[i]
    movsd   (%rdx), %xmm2       # Load y[i]
    mulsd   %xmm0, %xmm1        # XMM1 = a * x[i] (low 64 bits of XMM0 hold 'a')
    addsd   %xmm2, %xmm1        # XMM1 += y[i]
    movsd   %xmm1, (%rdx)       # Store result to y[i]

    addq    $8, %rsi            # Advance x pointer by 8 bytes
    addq    $8, %rdx            # Advance y pointer by 8 bytes
    decq    %rdi
    jnz     .Lscalar_loop_body

.Ldone:
    vzeroupper                  # Clear upper YMM state for AVX-SSE transition
    ret

.size axpy, .-axpy
