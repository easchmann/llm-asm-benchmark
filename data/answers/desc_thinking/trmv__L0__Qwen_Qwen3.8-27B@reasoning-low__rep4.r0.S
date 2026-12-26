    .text
    .globl trmv
    .type  trmv, @function

trmv:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // rdi = n, rsi = L, rdx = x, rcx = y
    movq    %rdx, %r10         // r10 = x base (caller-saved, free to use)
    xorq    %r12, %r12         // i = 0
    cmpq    $0, %rdi
    jle     .done

.outer:
    // r12 = i
    // Compute L row start: L + i * n
    movq    %rdi, %r13
    imulq   %r12, %r13
    leaq    (%rsi, %r13), %r13   // r13 -> L[i*n]

    movq    %r10, %r14           // r14 -> x[0]
    leaq    1(%r12), %r15        // r15 = i + 1 (element count)

    vzeroapd %ymm0               // accumulator = 0

    // --- Main 8-wide inner loop ---
.align 4
.inner_main:
    cmpq    $8, %r15
    jl      .inner_tail
    vmovupd (%r13), %ymm2
    vmovupd (%r14), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $64, %r13
    addq    $64, %r14
    subq    $8, %r15
    jmp     .inner_main

    // --- Scalar tail (0..7 remaining elements) ---
.inner_tail:
    testq   %r15, %r15
    jz      .hsum
.tail_loop:
    movsd   (%r13), %xmm1
    movsd   (%r14), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r13
    addq    $8, %r14
    decq    %r15
    jnz     .tail_loop

    // --- Horizontal sum of ymm0 ---
.hsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0       // [s0, s1, s2, s3] = pairs of 4
    vpshufd $0x4E, %xmm0, %xmm1       // [s2, s3, s0, s1]
    vaddpd  %xmm1, %xmm0, %xmm0       // [s0+s2, s1+s3, s0+s2, s1+s3]
    vpshufd $0x49, %xmm0, %xmm1       // [s1+s3, s0+s2, s1+s3, s0+s2]
    vaddpd  %xmm1, %xmm0, %xmm0       // [sum, sum, sum, sum]

    movsd   %xmm0, (%rcx)            // y[i] = sum

    addq    $8, %rcx
    incq    %r12
    cmpq    %rdi, %r12
    jl      .outer

.done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size  trmv, .-trmv
