# double dot(long n, const double *x, const double *y)
# System V AMD64 ABI: n -> rdi, x -> rsi, y -> rdx, return in xmm0
# Uses AVX (256-bit) for the main loop, SSE2-style scalar math for the tail.

    .text
    .globl dot
    .type  dot, @function
dot:
    # xmm0 = accumulator for vector part (4 doubles per iteration)
    vpxor   %xmm0, %xmm0, %xmm0        # zero full ymm0
    vpxor   %xmm1, %xmm1, %xmm1        # zero full ymm1 (scalar tail accumulator)

    # rcx = number of doubles processed in the vector loop (multiple of 4)
    mov     %rdi, %rcx
    and     $-4, %rcx

    # r8  = tail count (n % 4)
    mov     %rdi, %r8
    and     $3, %r8

    # Skip the vector loop if there is nothing to do there.
    test    %rcx, %rcx
    jz      .Ltail

    lea     (%rsi, %rcx, 8), %rax      # end pointer for x (vector part)
    lea     (%rdx, %rcx, 8), %r9       # end pointer for y (vector part)

.Lloop:
    vmovupd (%rsi), %ymm2              # x[i..i+3]
    vmulpd  (%rdx), %ymm2, %ymm2       # x[i..i+3] * y[i..i+3]
    vaddpd  %ymm2, %ymm0, %ymm0        # accumulate
    add     $32, %rsi
    add     $32, %rdx
    cmp     %rax, %rsi
    jne     .Lloop

.Ltail:
    # rsi and rdx now point at element (rcx); process the remaining r8 elements.
    test    %r8, %r8
    jz      .Ldone
.Ltail_loop:
    movsd   (%rsi), %xmm2              # x[i]
    mulsd   (%rdx), %xmm2              # x[i] * y[i]
    addsd   %xmm2, %xmm1               # accumulate scalar tail
    add     $8, %rsi
    add     $8, %rdx
    dec     %r8
    jne     .Ltail_loop

.Ldone:
    # add scalar tail into the low lane of the vector accumulator
    vaddsd  %xmm1, %xmm0, %xmm0
    vzeroupper
    ret

    .size dot, .-dot
