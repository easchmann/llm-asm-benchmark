    .text
    .globl dot
dot:
    // rdi = n, rsi = x, rdx = y
    // We will use AVX2 if available, with a scalar fallback for small n.

    xorps   %xmm0, %xmm0        // s = 0.0

    // If n <= 0, return 0. (Will not happen per spec, but safe.)
    cmp     $0, %rdi
    jle     .Ldone

    // Check if n >= 8 to use vectorized loop
    cmp     $8, %rdi
    jl      .Lscalar

    // --- Vectorized loop using 256-bit (AVX2) ---
    vzeroall                    // zero all ymm registers (optional, but good for safety)

    // We'll process 8 elements at a time (since double is 8 bytes)
    mov     %rdi, %r8           // r8 = n
    shr     $3, %r8             // r8 = n / 8
    shl     $3, %r8             // r8 = (n/8)*8  — number of elements to process vectorized
    mov     %r8, %rcx
    neg     %r8                 // r8 = -n_vec
    lea     (%rsi,%rdx), %rax   // not used, just for alignment check
    mov     %rsi, %r9
    mov     %rdx, %r10

    // Use ymm0 as accumulator
    vxorps  %ymm0, %ymm0, %ymm0 // accumulator = 0

    // Use r11 as index
    xor     %r11, %r11

.Lvector_loop:
    vmovupd (%r9,%r11,8), %ymm1
    vmovupd (%r10,%r11,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    add     $8, %r11
    cmp     %r11, %rcx
    jg      .Lvector_loop

    // Horizontal sum of ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1   // ymm1 = high half
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovddup %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0          // now xmm0 has sum of all 4
    vzeroupper

    // Add to scalar result
    vaddsd  %xmm0, %xmm0, %xmm0? // Actually that doubles; instead:
    // We will keep scalar sum in xmm0, then add vector sum
    // We had xmm0 from accumulator; we already have it.
    // But we need to combine: already in xmm0.

    // Handle remainder (n % 8)
    mov     %rdi, %rcx
    and     $7, %rcx             // remainder
    // We still have r9, r10 pointing to start, and r11 = 8 * (n/8)
    lea     (%r9,%r11,8), %rsi   // x += 8*vec_count
    lea     (%r10,%r11,8), %rdx   // y += 8*vec_count
    mov     %rcx, %rdi
    jmp     .Lscalar

.Lscalar:
    // rdi = n (remaining count), rsi = x, rdx = y, xmm0 = current sum
    xor     %rax, %rax
.Lscalar_loop:
    test    %rdi, %rdi
    jle     .Ldone
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   (%rdx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    dec     %rdi
    jmp     .Lscalar_loop

.Ldone:
    ret
