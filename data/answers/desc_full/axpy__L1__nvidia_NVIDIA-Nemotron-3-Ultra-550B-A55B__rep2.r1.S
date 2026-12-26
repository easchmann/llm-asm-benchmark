.section .text
.globl axpy
.type axpy, @function
axpy:
    # System V AMD64 calling convention:
    # RDI = n (long)
    # XMM0 = a (double)
    # RSI = x (const double*)
    # RDX = y (double*)

    # Broadcast scalar 'a' to all 4 lanes of ymm0
    vbroadcastsd    %xmm0, %ymm0

    # Check if n <= 3, if so skip vector loop
    cmpq    $3, %rdi
    jle     .Lscalar

.Lvector:
    # Load 4 doubles from x (rsi) and y (rdx)
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2

    # Compute a * x + y
    vmulpd  %ymm0, %ymm1, %ymm1   # ymm1 = a * x
    vaddpd  %ymm2, %ymm1, %ymm1   # ymm1 = a*x + y

    # Store result to y
    vmovupd %ymm1, (%rdx)

    # Advance pointers by 4 elements (32 bytes)
    addq    $32, %rsi
    addq    $32, %rdx

    # Decrement count by 4
    subq    $4, %rdi
    jg      .Lvector                # Continue while n > 0 (i.e. at least 4 left)

.Lscalar:
    # Handle remainder (0 to 3 elements)
    testq   %rdi, %rdi
    jz      .Ldone

.Lscalar_loop:
    movsd   (%rsi), %xmm1           # Load x[i]
    mulsd   %xmm0, %xmm1            # xmm1 = a * x[i]
    addsd   (%rdx), %xmm1           # xmm1 += y[i]
    movsd   %xmm1, (%rdx)           # Store y[i]

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Ldone:
    ret
.size axpy, .-axpy
