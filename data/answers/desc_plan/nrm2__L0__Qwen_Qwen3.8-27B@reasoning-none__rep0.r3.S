    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Return in xmm0

    mov     rax, rdi          # rax = n (remaining count)
    # rsi = x pointer (already set)

    # Zero the accumulator (ymm0)
    vpxor   ymm0, ymm0, ymm0

    # If n < 4, skip the main vector loop
    cmp     rax, 4
    jb      .Ltail

.Lmain_loop:
    # Load 4 doubles (32 bytes) from rsi
    vmovupd ymm1, [rsi]
    # Square
    vmulpd  ymm1, ymm1, ymm1
    # Accumulate
    vaddpd  ymm0, ymm0, ymm1
    # Advance
    add     rsi, $32
    sub     rax, $4
    cmp     rax, 4
    jae     .Lmain_loop

.Ltail:
    # Process remaining 0-3 elements with scalar SSE
    # Use xmm1 as tail accumulator
    vpxor   xmm1, xmm1, xmm1  # xmm1 = 0.0

    # rax = number of remaining elements (0 to 3)
    test    rax, rax
    jz      .Ldone_tail

.Ltail_loop:
    # Load one double
    movsd   xmm2, [rsi]
    # Square
    vmulsd  xmm2, xmm2, xmm2
    # Add to tail accumulator
    vaddsd  xmm1, xmm1, xmm2
    # Advance
    add     rsi, $8
    dec     rax
    test    rax, rax
    jnz     .Ltail_loop

.Ldone_tail:
    # Add tail sum (xmm1) to the low 64 bits of ymm0
    vaddsd  ymm0, ymm0, xmm1

    # Compute square root of the low 64 bits of ymm0
    vsqrtsd ymm0, ymm0, ymm0

    # Result is in the low 64 bits of ymm0, which overlaps with xmm0
    # Per System V ABI, double return value is in xmm0
    ret

    .size nrm2, .-nrm2
