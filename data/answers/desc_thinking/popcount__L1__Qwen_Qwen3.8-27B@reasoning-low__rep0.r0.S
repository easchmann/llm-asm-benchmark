    .text
    .globl popcount
    .type popcount, @function

popcount:
    # void popcount(long n, const unsigned long *a, long *counts)
    # System V: rdi = n, rsi = a, rdx = counts
    testq   %rdi, %rdi
    jz      .Lend

    pushq   %rbx
    pushq   %r12
    pushq   %r13

    movq    %rsi, %r12            # r12 = a
    movq    %rdx, %r13            # r13 = counts
    movq    %rdi, %rbx            # rbx = n (for remainder)

    # Split n into (n/4) groups of 4 and n%4 remainder
    movq    %rdi, %rcx
    shrq    $2, %rcx              # rcx = n/4 (main loop iterations)
    andq    $3, %rbx              # rbx = n%4 (remainder count)

    # Load 256-bit constant masks
    vmovdqa .Lmask55(%rip),  %ymm5     # 0x5555555555555555
    vmovdqa .Lmask33(%rip),  %ymm6     # 0x3333333333333333
    vmovdqa .Lmask0F(%rip),  %ymm7     # 0x0F0F0F0F0F0F0F0F
    vmovdqa .Lmult32(%rip),  %ymm8     # 0x01010101 in each 32-bit lane
    vmovdqa .LloByte(%rip),  %ymm9     # 0x00000000000000FF per 64-bit lane

    # ─── Main loop: 4 elements per iteration ───
.Lmain:
    vmovdqu (%r12), %ymm0

    # Step 1: x -= (x >> 1) & 0x5555555555555555
    vpsrlq  $1, %ymm0, %ymm1
    vpand   %ymm5, %ymm1, %ymm1
    vpsubq  %ymm1, %ymm0, %ymm0

    # Step 2: x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    vpsrlq  $2, %ymm0, %ymm1
    vpand   %ymm6, %ymm1, %ymm1
    vpand   %ymm6, %ymm0, %ymm2
    vpaddq  %ymm1, %ymm2, %ymm0

    # Step 3: x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    vpsrlq  $4, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpand   %ymm7, %ymm0, %ymm0

    # Step 4: Sum the 8 bytes per 64-bit lane using multiply trick
    #   Multiply each 32-bit half by 0x01010101 → byte-sum lands in bits 24-31
    vpmull  %ymm8, %ymm0, %ymm0
    #   Shift right 24 to bring sum into low byte of each 32-bit lane
    vpsrld  $24, %ymm0, %ymm0
    #   Add the two 32-bit halves of each 64-bit lane
    vpsllq  $32, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    #   Mask to keep only the result byte (popcount ≤ 64)
    vpand   %ymm9, %ymm0, %ymm0

    vmovdqu %ymm0, (%r13)

    addq    $32, %r12
    addq    $32, %r13
    decq    %rcx
    jnz     .Lmain

    # ─── Remainder: 0–3 elements, scalar software popcount ───
.Lrem:
    movq    (%r12), %rax
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    $0x5555555555555555, %rcx
    subq    %rcx, %rax

    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    $0x3333333333333333, %rcx
    andq    $0x3333333333333333, %rax
    addq    %rcx, %rax

    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    $0x0F0F0F0F0F0F0F0F, %rax

    imulq   $0x0101010101010101, %rax
    shrq    $56, %rax

    movq    %rax, (%r13)
    addq    $8, %r12
    addq    $8, %r13
    decq    %rbx
    jnz     .Lrem

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
.Lend:
    ret
    .size popcount, .-popcount

    .section .rodata
    .align 32
.Lmask55:
    .quad   0x5555555555555555, 0x5555555555555555
    .quad   0x5555555555555555, 0x5555555555555555
.Lmask33:
    .quad   0x3333333333333333, 0x3333333333333333
    .quad   0x3333333333333333, 0x3333333333333333
.Lmask0F:
    .quad   0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F
    .quad   0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F
.Lmult32:
    .quad   0x0101010101010101, 0x0101010101010101
    .quad   0x0101010101010101, 0x0101010101010101
.LloByte:
    .quad   0x00000000000000FF, 0x00000000000000FF
    .quad   0x00000000000000FF, 0x00000000000000FF
