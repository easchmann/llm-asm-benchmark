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
    movq    %rdi, %rbx            # rbx = n

    # Split n into (n/4) groups of 4 and n%4 remainder
    movq    %rdi, %rcx
    shrq    $2, %rcx              # rcx = n/4 (main loop iterations)
    andq    $3, %rbx              # rbx = n%4 (remainder count)

    # Generate 256-bit broadcast constants using AVX2
    movabs  $0x5555555555555555, %r11
    vmovq   %r11, %xmm5
    vpbroadcastq %xmm5, %ymm5

    movabs  $0x3333333333333333, %r11
    vmovq   %r11, %xmm6
    vpbroadcastq %xmm6, %ymm6

    movabs  $0x0F0F0F0F0F0F0F0F, %r11
    vmovq   %r11, %xmm7
    vpbroadcastq %xmm7, %ymm7

    movabs  $0x0101010101010101, %r11
    vmovq   %r11, %xmm8
    vpbroadcastq %xmm8, %ymm8

    movabs  $0x0001000100010001, %r11
    vmovq   %r11, %xmm9
    vpbroadcastq %xmm9, %ymm9

    # ─── Main loop: 4 elements per iteration ───
.Lmain:
    vmovdqu (%r12), %ymm0

    # Step 1: x -= (x >> 1) & 0x5555555555555555
    vpsrlq  $1, %ymm0, %ymm1
    vpand   %ymm5, %ymm1, %ymm1
    vpsubq  %ymm1, %ymm0, %ymm0

    # Step 2: x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
    vpsrlq  $2, %ymm0, %ymm1
    vpand   %ymm6, %ymm1, %ymm1
    vpand   %ymm6, %ymm0, %ymm2
    vpaddq  %ymm1, %ymm2, %ymm0

    # Step 3: x = (x + (x >> 4)) & 0x0F0F...
    vpsrlq  $4, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpand   %ymm7, %ymm0, %ymm0

    # Step 4: Sum the 8 bytes per 64-bit lane
    vpmaddubsw %ymm8, %ymm0, %ymm0
    vpmaddwd  %ymm9, %ymm0, %ymm0
    vpsrlq  $32, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    vmovdqu %ymm0, (%r13)

    addq    $32, %r12
    addq    $32, %r13
    decq    %rcx
    jnz     .Lmain

    # ─── Remainder: 0-3 elements, scalar popcount ───
    testq   %rbx, %rbx
    jz      .Ldone

    # Load scalar constants into registers (r8, r10, r11 are caller-saved)
    movabs  $0x5555555555555555, %r10
    movabs  $0x3333333333333333, %r11
    movabs  $0x0F0F0F0F0F0F0F0F, %r8

.Lrem:
    movq    (%r12), %rax
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r10, %rcx
    subq    %rcx, %rax

    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    %r11, %rcx
    andq    %r11, %rax
    addq    %rcx, %rax

    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r8, %rax

    # Sum the 8 byte-counts: multiply by 0x0101010101010101, take top byte
    movabs  $0x0101010101010101, %rcx
    imulq   %rcx, %rax
    shrq    $56, %rax

    movq    %rax, (%r13)
    addq    $8, %r12
    addq    $8, %r13
    decq    %rbx
    jnz     .Lrem

.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
.Lend:
    ret
    .size popcount, .-popcount
