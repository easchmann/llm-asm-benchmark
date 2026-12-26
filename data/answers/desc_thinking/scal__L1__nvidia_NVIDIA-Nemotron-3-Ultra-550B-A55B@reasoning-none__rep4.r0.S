.text
.globl scal
.type scal, @function

scal:
    # System V AMD64 ABI:
    # RDI = n (long)
    # RSI = a (double)
    # RDX = x (double *)

    testq   %rdi, %rdi
    jle     .Lend

    vmovsd  %xmm1, %xmm0          # broadcast scalar 'a' to xmm0 (low 64 bits)
    vbroadcastsd %xmm0, %ymm0     # broadcast to all 4 lanes of ymm0 (AVX)
    # Alternative for AVX2: vbroadcastsd %xmm0, %ymm0 (same instruction)

    movq    %rdi, %rcx            # copy n to rcx for loop counter
    shrq    $2, %rcx              # rcx = n / 4 (number of 4-element vectors)
    jz      .Lscalar_loop         # if n < 4, skip vector loop

    .p2align 4
.Lvector_loop:
    vmovupd (%rdx), %ymm1         # load 4 doubles (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1   # ymm1 = a * ymm1
    vmovupd %ymm1, (%rdx)         # store 4 doubles
    addq    $32, %rdx             # advance pointer by 4 * 8 = 32 bytes
    decq    %rcx
    jnz     .Lvector_loop

    # Handle remainder (n % 4)
    movq    %rdi, %rcx
    andq    $3, %rcx              # rcx = n % 4
    jz      .Lend

.Lscalar_loop:
    vmovsd  (%rdx), %xmm1         # load 1 double
    vmulsd  %xmm0, %xmm1, %xmm1   # xmm1 = a * xmm1
    vmovsd  %xmm1, (%rdx)         # store 1 double
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop

.Lend:
    vzeroupper                    # good practice after AVX before legacy SSE/return
    ret

.size scal, .-scal
