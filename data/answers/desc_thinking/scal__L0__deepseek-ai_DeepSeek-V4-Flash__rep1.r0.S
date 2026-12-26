    .text
    .globl scal
    .type scal, @function
scal:
    # System V: rdi = n, xmm0 = a, rsi = x
    test    %rdi, %rdi
    jle     .Ldone              # if n <= 0, return

    # Broadcast a into a vector register
    vbroadcastsd %xmm0, %ymm0   # ymm0 = {a, a, a, a}

    # Main loop with AVX2 (8 doubles per iteration)
    xor     %rax, %rax          # i = 0
    mov     %rdi, %rcx
    and     $7, %rcx            # remainder = n % 8
    shr     $3, %rdi            # n8 = n / 8
    test    %rdi, %rdi
    je      .Lremainder         # if no full 8-element blocks

.Lloop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)
    add     $8, %rax
    dec     %rdi
    jnz     .Lloop

.Lremainder:
    # Handle remaining elements (0 to 7)
    test    %rcx, %rcx
    je      .Ldone
    # Scalar loop for remainder
    lea     (%rsi,%rax,8), %rdx
.Lremloop:
    movsd   (%rdx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx)
    add     $8, %rdx
    dec     %rcx
    jnz     .Lremloop

.Ldone:
    vzeroupper                  # Clear upper ymm state
    ret
    .size scal, .-scal
