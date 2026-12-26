// scal.S - x86-64 AT&T syntax
// void scal(long n, double a, double *x)
// x[i] = a * x[i] for i = 0..n-1

    .text
    .globl scal
    .type scal, @function

scal:
    // System V: rdi = n, xmm0 = a, rsi = x
    // Preserve xmm0 (scalar) for later multiplication
    // We'll use SSE/AVX for performance.

    // Check if n == 0? But spec says n >= 1, so no need.

    // Vector width: let's use 256-bit ops (4 doubles)
    // We'll process unaligned as needed.

    // First, handle small n (n < 4) separately.
    cmp $4, %rdi
    jl .Lsmall

    // For n >= 4, we can use AVX.
    // Broadcast a into a 256-bit register.
    vbroadcastsd %xmm0, %ymm0   // ymm0 = {a,a,a,a}

    // Main loop: process 4 at a time.
    // We'll ensure we don't read past the end by checking remaining count.
    // Since n can be any value, we'll use a countdown loop.

    xor %rax, %rax              // rax = 0 (index counter)
    mov %rdi, %rcx              // rcx = n
    shr $2, %rcx                // rcx = n/4 (number of full vector iterations)
    test %rcx, %rcx
    jz .Lremainder              // if n/4 == 0, skip main loop

.Lloop:
    vmovupd (%rsi,%rax,8), %ymm1   // load 4 doubles from x
    vmulpd %ymm0, %ymm1, %ymm1     // ymm1 = a * ymm1
    vmovupd %ymm1, (%rsi,%rax,8)   // store back
    add $4, %rax                    // index += 4
    dec %rcx
    jnz .Lloop

.Lremainder:
    // Remaining elements: n % 4 = (rdi - rax) elements
    mov %rdi, %rcx
    sub %rax, %rcx                 // rcx = remaining count (0..3)
    // We can also compute remainder as rdi & 3, but this is fine.
    test %rcx, %rcx
    jz .Ldone

    // Process remaining 1-3 elements with SSE (128-bit) or scalar.
    // For simplicity, use scalar loop.
    // However, note that we have already broadcast a into ymm0, but we'll use scalar a from xmm0.
    // Since we mutated xmm0, we need to reload a. Actually we used vbroadcastsd which overwrote ymm0, but xmm0 still contains the original a? 
    // In AT&T syntax, vbroadcastsd %xmm0, %ymm0  - the source is xmm0 (lower 128 bits of ymm0) and dest ymm0, overwriting ymm0 entirely. However, the original a is in xmm0 before the call, and after vbroadcast, xmm0 still holds the original a? Actually vbroadcastsd does not change the source register, only the destination. So xmm0 still holds the original a. Good.
    // We can use scalar doubles or SSE. Let's do scalar.

.Lsmall:
    // Handle n < 4: just scalar loop
    // rdi = n, xmm0 = a, rsi = x
    // We'll preserve rsi, rdi
    test %rdi, %rdi
    jz .Ldone

    mov $0, %rax
.Lsmall_loop:
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%rax,8)
    inc %rax
    cmp %rdi, %rax
    jl .Lsmall_loop
    jmp .Ldone

.Lremainder_loop:
    // scalar loop for remainder (1-3 elements)
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%rax,8)
    inc %rax
    dec %rcx
    jnz .Lremainder_loop

.Ldone:
    vzeroupper              // clear upper halves of YMM registers (good practice)
    ret

    .size scal, .-scal
