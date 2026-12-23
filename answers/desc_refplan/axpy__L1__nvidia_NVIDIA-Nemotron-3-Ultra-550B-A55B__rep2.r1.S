.section .text
.global axpy
.type axpy, @function

axpy:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double *)
    # rdx = y (double *)

    # Compute end of vector part: n rounded down to multiple of 4
    movq    %rdi, %rax
    andq    $-4, %rax                 # rax = n & -4

    # Broadcast scalar a to all four lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Element index i = 0
    xorq    %rcx, %rcx

# Vector loop: process 4 doubles per iteration (256-bit AVX)
.Lvector_loop:
    cmpq    %rax, %rcx
    jge     .Lscalar_loop

    # Load x[i..i+3] (unaligned)
    vmovupd (%rsi, %rcx, 8), %ymm1
    # Multiply by a
    vmulpd  %ymm0, %ymm1, %ymm1
    # Add y[i..i+3] (unaligned)
    vaddpd  (%rdx, %rcx, 8), %ymm1, %ymm1
    # Store result to y[i..i+3] (unaligned)
    vmovupd %ymm1, (%rdx, %rcx, 8)

    addq    $4, %rcx
    jmp     .Lvector_loop

# Scalar loop: process remaining 0..3 elements
.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    # Load x[i]
    vmovsd  (%rsi, %rcx, 8), %xmm1
    # Multiply by a (xmm0 still holds a)
    vmulsd  %xmm0, %xmm1, %xmm1
    # Add y[i]
    vaddsd  (%rdx, %rcx, 8), %xmm1, %xmm1
    # Store y[i]
    vmovsd  %xmm1, (%rdx, %rcx, 8)

    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    # Clean up upper YMM state
    vzeroupper
    ret

.size axpy, .-axpy
