    .text
    .globl scal
    .type scal, @function
scal:
    # scal(long n, double a, double *x)
    # System V calling convention:
    #   %rdi = n
    #   %xmm0 = a (double)
    #   %rsi = x (pointer to double array)
    #
    # We need to compute x[i] = a * x[i] for i = 0..n-1

    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    # %rdi = n
    # %xmm0 = a
    # %rsi = x

    # We'll process in chunks of 4 doubles at a time using AVX (256-bit registers hold 4 doubles)
    # Actually, let's use SSE2 for simplicity and portability, or use AVX2.
    # Let's use AVX for 256-bit operations: ymm registers hold 4 doubles.

    # Save the scalar 'a' in a YMM register, broadcast it
    # %xmm0 has 'a' in the low 64 bits. We need to broadcast it to all 4 lanes.
    # Use vpbroadcastsd or we can use vbroadcastsd from a memory location, but we have it in xmm.
    # Let's use vpmovsd or just multiply directly.

    # Actually, let's think about this more carefully.
    # We have 'a' in %xmm0 (low 64 bits). We want to broadcast it to all 4 64-bit lanes of a ymm register.
    # We can use:
    #   vextracti128 $1, %ymm0, %ymm0  -- no, we don't have it in ymm yet
    # Let's do:
    #   vmovsd %xmm0, %xmm1  -- copy to another reg? No, let's broadcast.
    #
    # Better approach:
    #   Use vpbroadcastsd to broadcast the 64-bit value from memory or from xmm.
    #   Since 'a' is in %xmm0, we can store it to a stack location and broadcast from there,
    #   or use:
    #     vinserti128 to put it in high 128 bits too, then...
    #
    # Simplest: 
    #   vmovsd %xmm0, %xmm1    # xmm1 = a
    #   vshufps $0x44, %xmm1, %xmm1, %xmm1  # broadcast to both 32-bit halves
    #   But that's for floats. For doubles:
    #   Actually, vshufpd $0, %xmm1, %xmm1, %xmm1 would broadcast the low double to both? No.
    #
    # Let's use a different approach. Store 'a' to stack, then broadcast from memory.
    # Or: use vpbroadcastsd which takes a 64-bit source.
    #
    # According to Intel SDM, vpbroadcastsd ymm, m64 broadcasts the 64-bit value from memory to all 4 quadwords.
    # There's also a form that broadcasts from xmm? Let me check.
    # vpbroadcastsd ymm, xmm broadcasts the low 64 bits of xmm to all 4 quadwords of ymm. Yes!
    #
    # So:
    #   vpbroadcastsd %xmm0, %ymm1    # ymm1 = broadcast of 'a'

    # Let's proceed:
    vpbroadcastsd   %xmm0, %ymm1      # %ymm1 = [a, a, a, a]

    # %rsi = x pointer
    # %rdi = n

    # We'll process 4 doubles at a time.
    # Number of 4-double chunks: n / 4
    # Remaining: n % 4

    movq    %rdi, %r12                # r12 = n
    movq    %rsi, %r13                # r13 = x

    # Process in chunks of 4
    # r12 = remaining count
    # We'll loop while r12 >= 4
    # For the remainder, process 1-3 doubles

    # Main loop: process 4 at a time
    # Use cmp and loop
    # Since n >= 1, we handle it.

    # Let's use a while loop with decrement.
    # r14 = x pointer (current)
    # r15 = remaining

    movq    %r13, %r14                # r14 = current pointer
    movq    %r12, %r15                # r15 = remaining

    # Process as many groups of 4 as possible
.Lmain_loop:
    cmpq    $4, %r15
    jl      .Ltail                    # if remaining < 4, go to tail

    # Load 4 doubles from x
    vmovaps   0(%r14), %ymm0
    # Multiply by ymm1 (which has broadcasted 'a')
    vmulpd    %ymm1, %ymm0, %ymm0
    # Store back
    vmovaps   %ymm0, 0(%r14)

    addq    $32, %r14                 # advance pointer by 32 bytes (4 doubles)
    subq    $4, %r15                  # decrement remaining by 4
    jmp     .Lmain_loop

.Ltail:
    # Process remaining 1-3 doubles
    # r15 = 0, 1, 2, or 3
    # If r15 == 0, we're done
    testq   %r15, %r15
    jz      .Ldone

    # Use SSE2 for the tail (1-3 doubles)
    # For 3 doubles, we can load 2 doubles and process 1 separately, or load 3?
    # Actually, we can handle it case by case.

    # Let's handle it with a small loop or switch.
    # For simplicity, let's process one at a time for the tail.
.Ltail_loop:
    testq   %r15, %r15
    jz      .Ldone

    # Load one double
    movlpd  (%r14), %xmm0
    # Multiply by 'a' which is in the low 64 bits of ymm1, so xmm1 has 'a' in low 64 bits
    mulpd   %xmm1, %xmm0
    # Store back
    movlpd  %xmm0, (%r14)

    addq    $8, %r14
    decq    %r15
    jmp     .Ltail_loop

.Ldone:
    # Restore registers
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size scal, .-scal
