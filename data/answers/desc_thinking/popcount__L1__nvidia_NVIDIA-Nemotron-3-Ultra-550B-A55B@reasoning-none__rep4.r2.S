.section .text
.balign 32
.globl popcount
.type popcount, @function
popcount:
    # RDI = n (count)
    # RSI = a (input array)
    # RDX = counts (output array)

    testq   %rdi, %rdi
    jle     .Lreturn

    # RCX = remaining elements
    movq    %rdi, %rcx

    # Check alignment of RSI (input pointer)
    movq    %rsi, %rax
    andq    $31, %rax
    jz      .Lvector_loop_setup   # Already 32-byte aligned

    # Scalar prologue: process until RSI is 32-byte aligned or rcx == 0
    # Calculate elements needed to reach alignment (1 to 4)
    negq    %rax
    addq    $32, %rax             # rax = bytes to next 32-byte boundary (1..32)
    shrq    $3, %rax              # rax = elements to alignment (1..4)
    cmpq    %rcx, %rax
    cmova   %rcx, %rax            # rax = min(elements_to_align, remaining)
    testq   %rax, %rax
    jz      .Lvector_loop_setup

.Lscalar_align_loop:
    vmovq   (%rsi), %xmm0
    vpopcntq %xmm0, %xmm0
    vmovq   %xmm0, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %rcx
    decq    %rax
    jnz     .Lscalar_align_loop
    testq   %rcx, %rcx
    jz      .Lreturn

.Lvector_loop_setup:
    # RCX = remaining elements, RSI is 32-byte aligned
    # Process 4 elements per iteration (32 bytes = 4 x 64-bit)
    movq    %rcx, %rax
    shrq    $2, %rax              # rax = iteration count (remaining / 4)
    testq   %rax, %rax
    jz      .Lscalar_cleanup

.Lvector_loop:
    vmovdqu (%rsi), %ymm0
    vpopcntq %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rax
    jnz     .Lvector_loop

    # Handle remainder (0-3 elements)
    andq    $3, %rcx              # rcx = remaining % 4
    jz      .Lreturn

.Lscalar_cleanup:
    testq   %rcx, %rcx
    jz      .Lreturn
.Lscalar_loop:
    vmovq   (%rsi), %xmm0
    vpopcntq %xmm0, %xmm0
    vmovq   %xmm0, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop

.Lreturn:
    ret

.size popcount, .-popcount
