.section .text
.globl scal
.type scal, @function
scal:
    # rdi = n (long)
    # rsi = a (double)
    # rdx = x (double *)

    testq   %rdi, %rdi
    jle     .Ldone

    # Broadcast scalar 'a' to all lanes of YMM0
    vmovq   %rsi, %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Vectorized loop: process 4 doubles per iteration (256-bit)
    movq    %rdi, %rcx
    shrq    $2, %rcx              # rcx = n / 4
    testq   %rcx, %rcx
    jz      .Lremainder

.Lvector_loop:
    vmovupd (%rdx), %ymm1         # load 4 doubles (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1   # multiply by a
    vmovupd %ymm1, (%rdx)         # store back
    addq    $32, %rdx             # advance pointer by 4*8 bytes
    decq    %rcx
    jnz     .Lvector_loop

.Lremainder:
    # Handle remaining 0-3 elements with scalar code
    andq    $3, %rdi
    jz      .Ldone

    movq    %rdi, %rcx
.Lscalar_loop:
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1   # xmm0 holds a in low 64 bits
    vmovsd  %xmm1, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    ret
.size scal, .-scal
