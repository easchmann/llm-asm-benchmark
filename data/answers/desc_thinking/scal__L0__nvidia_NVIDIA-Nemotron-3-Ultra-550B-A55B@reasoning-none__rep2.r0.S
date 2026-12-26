.section .text
.align 16
.globl scal
.type scal, @function

scal:
    # Function prologue (optional, leaf function)
    # System V AMD64 ABI calling convention:
    #   RDI = n (long)
    #   XMM0 = a (double)
    #   RSI = x (double *)

    testq   %rdi, %rdi
    jle     .Lend

    # Broadcast scalar 'a' to all 4 lanes of YMM0
    vbroadcastsd %xmm0, %ymm0

    # RAX = remaining count
    movq    %rdi, %rax

    # Check for 256-bit alignment of x (RSI)
    testq   $31, %rsi
    jz      .Laligned_start

.Lunaligned_loop:
    # Process elements one by one until RSI is 32-byte aligned or count exhausted
    testq   %rax, %rax
    jz      .Lend
    vmulsd  (%rsi), %ymm0, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rax
    testq   $31, %rsi
    jnz     .Lunaligned_loop

.Laligned_start:
    # Main vector loop: process 4 doubles (32 bytes) per iteration
    cmpq    $4, %rax
    jl      .Ltail

.Lvector_loop:
    # Load 4 doubles (aligned)
    vmovapd (%rsi), %ymm1
    # Multiply
    vmulpd  %ymm0, %ymm1, %ymm1
    # Store 4 doubles (aligned)
    vmovapd %ymm1, (%rsi)
    addq    $32, %rsi
    subq    $4, %rax
    cmpq    $4, %rax
    jge     .Lvector_loop

.Ltail:
    # Process remaining 0-3 elements
    testq   %rax, %rax
    jz      .Lend

.Lscalar_loop:
    vmulsd  (%rsi), %ymm0, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rax
    jnz     .Lscalar_loop

.Lend:
    # Upper 128 bits of YMM0-YMM15 are caller-saved / volatile, no need to clear (vzeroupper)
    # unless we made a VEX->SSE transition, which we didn't (pure VEX).
    ret

.size scal, .-scal
