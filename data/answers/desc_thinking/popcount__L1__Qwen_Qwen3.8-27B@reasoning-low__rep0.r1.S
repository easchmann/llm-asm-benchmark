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
    vmovdqa .Lones(%rip),    %ymm8     # 0x0101010101010101
    vmovdqa .Lones16(%rip),  %ymm9     # 0x0001000100010001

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

    # Step 4: Sum the 8 bytes per 64-bit lane
    #   vpmaddubsw: multiply unsigned bytes by 1, add adjacent pairs -> 16-bit sums
    vpmaddubsw %ymm8, %ymm0, %ymm0
    #   vpmaddwd: multiply signed 16-bit by 1, add adjacent pairs -> 32-bit sums
    vpmaddwd  %ymm9, %ymm0, %ymm0
    #   Add the two 32-bit halves of each 64-bit lane
    vpsrlq  $32, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    vmovdqu %ymm0, (%r13)

    addq    $32, %r12
    addq    $32, %r13
    decq    %rcx
    jnz     .Lmain

    # ─── Remainder: 0-3 elements, scalar popcount ───
.Lrem:
    movq    (%r12), %rax
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    .Lmask55(%rip), %rcx
    subq    %rcx, %rax

    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    .Lmask33(%rip), %rcx
    andq    .Lmask33(%rip), %rax
    addq    %rcx, %rax

    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    .Lmask0F(%rip), %rax

    # Sum the 8 byte-counts: multiply by 0x0101010101010101, take top byte
    movq    .Lones(%rip), %rcx
    imulq   %rcx, %rax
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
    .align 32
.Lmask33:
    .quad   0x3333333333333333, 0x3333333333333333
    .quad   0x3333333333333333, 0x3333333333333333
    .align 32
.Lmask0F:
    .quad   0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F
    .quad   0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F
    .align 32
.Lones:
    .quad   0x0101010101010101, 0x0101010101010101
    .quad   0x0101010101010101, 0x0101010101010101
    .align 32
.Lones16:
    .quad   0x0001000100010001, 0x0001000100010001
    .quad   0x0001000100010001, 0x0001000100010001
