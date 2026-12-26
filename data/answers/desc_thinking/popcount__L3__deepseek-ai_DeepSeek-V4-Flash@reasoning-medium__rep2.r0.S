    .text
    .globl popcount

# Constants for SWAR bit count
    .section .rodata
    .align 32
mask_5555:
    .quad 0x5555555555555555, 0x5555555555555555, 0x5555555555555555, 0x5555555555555555
mask_3333:
    .quad 0x3333333333333333, 0x3333333333333333, 0x3333333333333333, 0x3333333333333333
mask_0f0f:
    .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
mask_ff:
    .quad 0x00000000000000ff, 0x00000000000000ff, 0x00000000000000ff, 0x00000000000000ff

    .text
popcount:
    # rdi = n, rsi = a, rdx = counts
    movq   %rdi, %r8          # n
    movq   %rsi, %r9          # a
    movq   %rdx, %r10         # counts

    cmpq   $4, %r8
    jl     .Lscalar

    # Load constants once
    vmovdqa mask_5555(%rip), %ymm14
    vmovdqa mask_3333(%rip), %ymm13
    vmovdqa mask_0f0f(%rip), %ymm12
    vmovdqa mask_ff(%rip), %ymm11

.Lvector_loop:
    vmovdqu (%r9), %ymm0

    # Step 1: x = x - ((x >> 1) & 0x555...)
    vpsrlq  $1, %ymm0, %ymm1
    vpand   %ymm14, %ymm1, %ymm1
    vpsubq  %ymm1, %ymm0, %ymm0

    # Step 2: x = (x & 0x333...) + ((x >> 2) & 0x333...)
    vpand   %ymm13, %ymm0, %ymm1
    vpsrlq  $2, %ymm0, %ymm2
    vpand   %ymm13, %ymm2, %ymm2
    vpaddq  %ymm2, %ymm1, %ymm0

    # Step 3: x = (x + (x >> 4)) & 0x0f0f...
    vpsrlq  $4, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpand   %ymm12, %ymm0, %ymm0

    # Step 4: horizontal adds
    vpsrlq  $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpsrlq  $16, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpsrlq  $32, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    # Extract low byte of each 64-bit lane
    vpand   %ymm11, %ymm0, %ymm0

    vmovdqu %ymm0, (%r10)

    addq    $32, %r9
    addq    $32, %r10
    subq    $4, %r8
    cmpq    $4, %r8
    jge     .Lvector_loop

.Lscalar:
    testq   %r8, %r8
    jle     .Ldone

.Lscalar_loop:
    movq    (%r9), %rax
    # Apply same SWAR bit count in scalar mode

    movq    %rax, %rcx
    shrq    $1, %rcx
    movabs  $0x5555555555555555, %rdx
    andq    %rdx, %rcx
    subq    %rcx, %rax

    movq    %rax, %rcx
    movabs  $0x3333333333333333, %rdx
    andq    %rdx, %rcx
    movq    %rax, %rsi
    shrq    $2, %rsi
    andq    %rdx, %rsi
    addq    %rsi, %rcx
    movq    %rcx, %rax

    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    movabs  $0x0f0f0f0f0f0f0f0f, %rdx
    andq    %rdx, %rax

    movq    %rax, %rcx
    shrq    $8, %rcx
    addq    %rcx, %rax
    movq    %rax, %rcx
    shrq    $16, %rcx
    addq    %rcx, %rax
    movq    %rax, %rcx
    shrq    $32, %rcx
    addq    %rcx, %rax

    andq    $0xff, %rax
    movq    %rax, (%r10)

    addq    $8, %r9
    addq    $8, %r10
    decq    %r8
    jne     .Lscalar_loop

.Ldone:
    ret

    .section .note.GNU-stack,"",@progbits
