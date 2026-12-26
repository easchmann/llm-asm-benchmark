    .text
    .globl scal
    .type scal, @function

scal:
    # System V calling convention:
    # rdi = n (long)
    # rsi = a (double) - passed in xmm1 per System V for x87/SSE doubles
    # rdx = x (double*)
    
    # Save callee-saved registers we will use: rbx
    pushq   %rbx

    # Move x pointer to rbx
    movq    %rdx, %rbx

    # Load a from xmm1 into xmm0
    movsd   %xmm1, %xmm0

    # Broadcast a to all 4 lanes of ymm0
    # The correct syntax for vpbroadcastsd is: vpbroadcastsd src, dst
    # src can be a memory location or an XMM register
    vpbroadcastsd %xmm0, %ymm0

    # We'll use rdi as the remaining count (it already holds n)
    # rbx holds the current pointer into x

    # Vector loop: process 4 doubles at a time while n >= 4
1:  cmpq    $4, %rdi
    jl      2f          # if n < 4, jump to scalar loop

    # Load 32 bytes from x into ymm1
    vmovupd (%rbx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%rbx)

    # Advance pointer by 32 bytes, decrement count by 4
    addq    $32, %rbx
    subq    $4, %rdi
    jmp     1b

2:  # Scalar loop: process remaining 0-3 doubles
    testq   %rdi, %rdi
    jz      4f

3:  # Load scalar double from [rbx] into xmm1
    movsd   (%rbx), %xmm1
    # Multiply by a (in xmm0)
    mulsd   %xmm0, %xmm1
    # Store back
    movsd   %xmm1, (%rbx)

    addq    $8, %rbx
    subq    $1, %rdi
    testq   %rdi, %rdi
    jnz     3b

4:  # Epilogue: restore rbx and return
    popq    %rbx
    ret

    .size scal, .-scal
