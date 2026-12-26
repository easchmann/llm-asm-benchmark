.file "axpy.S"
.text
.globl axpy
.type axpy, @function
axpy:
    # RDI = n (long)
    # XMM0 = a (double)
    # RSI = x (const double *)
    # RDX = y (double *)

    # Compute vector iteration count (n/4) and remainder (n%4)
    movq    %rdi, %rcx            # RCX = n
    shrq    $2, %rcx              # RCX = n / 4
    movq    %rdi, %r8             # R8 = n
    andq    $3, %r8               # R8 = n % 4

    # Broadcast scalar 'a' to all four lanes of YMM0
    vbroadcastsd %xmm0, %ymm0     # YMM0 = [a, a, a, a]

    # Vector loop: process 4 doubles per iteration
    testq   %rcx, %rcx
    jz      .Lsca                 # Skip vector loop if n < 4

.Lvec:
    vmovupd (%rsi), %ymm1         # Load 4 doubles from x
    vmovupd (%rdx), %ymm2         # Load 4 doubles from y
    vmulpd  %ymm0, %ymm1, %ymm1   # YMM1 = a * x
    vaddpd  %ymm2, %ymm1, %ymm1   # YMM1 += y
    vmovupd %ymm1, (%rdx)         # Store result to y
    addq    $32, %rsi             # Advance x by 4*8 bytes
    addq    $32, %rdx             # Advance y by 4*8 bytes
    decq    %rcx
    jnz     .Lvec

    # Scalar remainder loop: process remaining 0-3 elements
.Lsca:
    testq   %r8, %r8
    jz      .Lend                 # Skip if remainder is 0

.Lsca_loop:
    movsd   (%rsi), %xmm1         # Load x[i]
    mulsd   %xmm0, %xmm1          # Multiply by a
    addsd   (%rdx), %xmm1         # Add y[i]
    movsd   %xmm1, (%rdx)         # Store result to y[i]
    addq    $8, %rsi              # Advance x by 8 bytes
    addq    $8, %rdx              # Advance y by 8 bytes
    decq    %r8
    jnz     .Lsca_loop

.Lend:
    ret

.size axpy, .-axpy
