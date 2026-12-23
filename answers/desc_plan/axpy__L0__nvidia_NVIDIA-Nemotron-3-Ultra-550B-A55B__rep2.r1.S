.section .text
.globl axpy
.type axpy, @function
axpy:
    # Broadcast scalar 'a' (in %xmm0) to all four lanes of %ymm0
    vbroadcastsd %xmm0, %ymm0

    # Compute vector loop count (n / 4) and remainder (n % 4)
    movq %rdi, %rcx          # %rcx = n
    shrq $2, %rcx            # %rcx = n >> 2
    movq %rdi, %r8           # %r8 = n
    andq $3, %r8             # %r8 = n & 3

    # Vector loop (processes 4 doubles per iteration)
    testq %rcx, %rcx
    jz .Lremainder

.Lvector_loop:
    vmovupd (%rsi), %ymm1           # load 4 doubles from x
    vmovupd (%rdx), %ymm2           # load 4 doubles from y
    vmulpd %ymm1, %ymm0, %ymm3      # %ymm3 = a * x
    vaddpd %ymm3, %ymm2, %ymm3      # %ymm3 = a*x + y
    vmovupd %ymm3, (%rdx)           # store 4 doubles to y
    addq $32, %rsi                  # advance x by 4*8 bytes
    addq $32, %rdx                  # advance y by 4*8 bytes
    decq %rcx
    jnz .Lvector_loop

# Scalar remainder loop (processes 1 double per iteration)
.Lremainder:
    testq %r8, %r8
    jz .Ldone

    vzeroupper                    # avoid AVX-to-SSE transition penalty

.Lscalar_loop:
    movsd (%rsi), %xmm1             # load 1 double from x
    mulsd %xmm0, %xmm1              # %xmm1 = a * x
    addsd (%rdx), %xmm1             # %xmm1 += y
    movsd %xmm1, (%rdx)             # store 1 double to y
    addq $8, %rsi                   # advance x by 8 bytes
    addq $8, %rdx                   # advance y by 8 bytes
    decq %r8
    jnz .Lscalar_loop

.Ldone:
    ret

.size axpy, .-axpy
