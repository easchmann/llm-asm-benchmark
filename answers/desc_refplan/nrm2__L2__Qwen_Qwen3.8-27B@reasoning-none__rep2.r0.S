    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # Arguments: rdi = n, rsi = x
    # Return: xmm0 = sqrt(sum x[i]^2)

    movq    %rdi, %r8         # r8 = n
    movq    %rsi, %rdx        # rdx = pointer to x, will advance

    # Compute number of elements to process in vector loop
    movq    %r8, %rcx
    andq    $-4, %rcx         # rcx = n_aligned = n & ~3

    # Compute tail length
    movq    %r8, %rax
    andq    $-4, %rax
    subq    %rax, %rax        # rax = 0, this is wrong
    # tail = n - (n & ~3)
    # Let me compute: n % 4 = n - (n & ~3)
    # I'll save this in a register
    movq    %r8, %rax
    andq    $-4, %rax
    # tail = r8 - rax
    # But I need both. Let me use rbx or something.
    # Actually, I can just compute the tail length and store it.
    # System V caller-saved: rax, rcx, rdx, r8, r9, r10, r11
    # Let me use r9 for tail length

    # Recompute:
    movq    %r8, %rax
    andq    $-4, %rax
    movq    %r8, %r9
    subq    %rax, %r9         # r9 = tail length = n - n_aligned

    # Clear vector accumulator
    vpxor   %ymm0, %ymm0, %ymm0

    # Vector loop
    testq   %rcx, %rcx
    je      .Lvector_done

.Lvector_loop:
    vmovup  0(%rdx), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rdx
    subq    $4, %rcx
    testq   %rcx, %rcx
    jnz     .Lvector_loop

.Lvector_done:
    # Reduce ymm0 to scalar in xmm0
    vextractf128  $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vshufpd   $1, %xmm0, %xmm0, %xmm1
    vaddpd    %xmm1, %xmm0, %xmm0

    # Scalar tail loop
    # r9 = tail length, rdx points to the start of the tail
    testq   %r9, %r9
    je      .Lsqrt

.Lscalar_loop:
    vmovsd  0(%rdx), %xmm1
    vmulpd  %xmm1, %xmm1, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    addq    $8, %rdx
    decq    %r9
    testq   %r9, %r9
    jnz     .Lscalar_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
