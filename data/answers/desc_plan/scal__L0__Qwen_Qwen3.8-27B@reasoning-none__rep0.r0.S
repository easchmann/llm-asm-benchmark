    .text
    .globl scal
    .type scal, @function

scal:
    # System V calling convention:
    # rdi = n (long)
    # rsi = a (double) - passed in xmm0 for floating point
    # rdx = x (double*)
    #
    # Save callee-saved registers we will use: rbx
    pushq   %rbx

    # Move x pointer to rbx
    movq    %rdx, %rbx

    # Load a into xmm0 (it's already in xmm0 by calling convention for doubles)
    # Actually, in System V AMD64 ABI, the first double argument is in xmm0, 
    # but wait - let me double check. The calling convention says:
    # Integer/pointer args: rdi, rsi, rdx, rcx, r8, r9
    # Float args: xmm0, xmm1, ...
    # 
    # So for void scal(long n, double a, double *x):
    # - n is in rdi (integer)
    # - a is in xmm0 (double, floating point arg)
    # - x is in rdx (pointer)
    #
    # So xmm0 already contains 'a'. Good.

    # Broadcast a to all 4 lanes of ymm0
    vpbroadcastsd %xmm0, %ymm0

    # We'll use rdi as the remaining count (it already holds n)
    # rbx holds the current pointer into x

    # Vector loop: process 4 doubles at a time while n >= 4
1:  cmpq    $4, %rdi
    jl      2f          # if n < 4, jump to scalar loop

    # Load 32 bytes from x into ymm1
    vmovupd %ymm0, %ymm2   # temporary: we'll load, multiply, store
    vmovupd 32(%rbx), %ymm1  # wait, no - we need to load from [rbx]
    
    # Let me redo this properly:
    # Load from [rbx], multiply by ymm0, store back to [rbx]
    vmovupd (%rbx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%rbx)

    # Advance pointer by 32 bytes, decrement count by 4
    addq    $32, %rbx
    subq    $4, %rdi
    jmp     1b

2:  # Scalar loop: process remaining 0-3 doubles
    cmpq    $0, %rdi
    je      3f          # if no more elements, jump to epilogue

3:  # Actually let me restructure: use a loop for scalar remainder
    # rdi has 1, 2, or 3 elements left
    testq   %rdi, %rdi
    jz      4f

5:  # Load scalar double from [rbx] into xmm1
    movsd   (%rbx), %xmm1
    # Multiply by a (in xmm0)
    mulsd   %xmm0, %xmm1
    # Store back
    movsd   %xmm1, (%rbx)

    addq    $8, %rbx
    subq    $1, %rdi
    testq   %rdi, %rdi
    jnz     5b

4:  # Epilogue: restore rbx and return
    popq    %rbx
    ret

    .size scal, .-scal
