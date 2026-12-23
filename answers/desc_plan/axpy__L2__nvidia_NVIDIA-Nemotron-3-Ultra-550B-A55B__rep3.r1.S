.code64
.section .text
.align 32
.globl axpy
.type axpy, @function

axpy:
    # System V AMD64 ABI calling convention:
    # RDI = n (long)
    # XMM0 = a (double)
    # RSI = x (const double *)
    # RDX = y (double *)

    # Compute vector iteration count (n/4) in RAX
    mov     %rdi, %rax
    shr     $2, %rax              # rax = n / 4

    # Compute remainder (n%4) in R8
    mov     %rdi, %r8
    and     $3, %r8               # r8 = n % 4

    # Broadcast scalar 'a' to all 4 lanes of YMM0
    vbroadcastsd %xmm0, %ymm0     # ymm0 = [a, a, a, a]

    # Vector loop: process 4 doubles per iteration
    test    %rax, %rax
    jz      .L_scalar_loop

.L_vector_loop:
    vmovupd (%rsi), %ymm1         # load 4 doubles from x (unaligned)
    vmovupd (%rdx), %ymm2         # load 4 doubles from y (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1   # ymm1 = x * a
    vaddpd  %ymm2, %ymm1, %ymm1   # ymm1 += y
    vmovupd %ymm1, (%rdx)         # store 4 doubles to y (unaligned)

    add     $32, %rsi             # advance x by 4*8 bytes
    add     $32, %rdx             # advance y by 4*8 bytes
    dec     %rax
    jnz     .L_vector_loop

    # Scalar remainder loop: process 1 double per iteration
.L_scalar_loop:
    test    %r8, %r8
    jz      .L_done

.L_scalar_iter:
    movsd   (%rsi), %xmm1         # load 1 double from x
    mulsd   %xmm0, %xmm1          # xmm1 *= a
    addsd   (%rdx), %xmm1         # xmm1 += y
    movsd   %xmm1, (%rdx)         # store 1 double to y

    add     $8, %rsi              # advance x by 8 bytes
    add     $8, %rdx              # advance y by 8 bytes
    dec     %r8
    jnz     .L_scalar_iter

.L_done:
    ret

.size axpy, .-axpy
