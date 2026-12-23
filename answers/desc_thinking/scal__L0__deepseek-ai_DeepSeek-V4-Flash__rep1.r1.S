    .text
    .globl scal
    .type scal, @function
scal:
    # System V: rdi = n, xmm0 = a, rsi = x
    test    %rdi, %rdi
    jle     .Ldone              # if n <= 0, return

    # Save original scalar a in xmm1 (for remainder handling)
    movsd   %xmm0, %xmm1

    # Broadcast a into ymm0 for vector operations
    vbroadcastsd %xmm0, %ymm0   # ymm0 = {a, a, a, a}

    # Main loop with AVX2 (8 doubles per iteration)
    xor     %rax, %rax          # i = 0
    mov     %rdi, %rcx
    and     $7, %rcx            # remainder = n % 8
    shr     $3, %rdi            # n8 = n / 8
    test    %rdi, %rdi
    je      .Lremainder         # if no full 8-element blocks

.Lloop:
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)
    add     $8, %rax
    dec     %rdi
    jnz     .Lloop

.Lremainder:
    # Handle remaining elements (0 to 7)
    test    %rcx, %rcx
    je      .Ldone
    # Scalar loop using original scalar a (in xmm1)
    lea     (%rsi,%rax,8), %rdx
.Lremloop:
    movsd   (%rdx), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdx)
    add     $8, %rdx
    dec     %rcx
    jnz     .Lremloop

.Ldone:
    vzeroupper                  # Clear upper ymm state
    ret
    .size scal, .-scal
