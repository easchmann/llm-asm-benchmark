    .text
    .globl axpy
    .type axpy, @function

axpy:
    # void axpy(long n, double a, const double *x, double *y)
    # System V calling convention:
    #   rdi = n
    #   xmm0 = a (double)
    #   rdx = x
    #   rcx = y

    # Check if n <= 0 (though spec says n >= 1, be safe)
    testq   %rdi, %rdi
    jle     .Laxpy_done

    # Save callee-saved registers we will clobber
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # rdi = n (remaining count)
    # xmm0 = a
    # rdx = x pointer
    # rcx = y pointer

    # Compute remainder = n % 8
    movq    %rdi, %r12
    andq    $7, %r12

    # Process the first (n % 8) elements with scalar operations
.Laxpy_tail:
    testq   %r12, %r12
    jz      .Laxpy_tail_done

    # y[i] = a * x[i] + y[i]
    movsd   (%rdx), %xmm1       # load x[i]
    mulsd   %xmm0, %xmm1        # xmm1 = a * x[i]
    addsd   (%rcx), %xmm1       # xmm1 = a * x[i] + y[i]
    movsd   %xmm1, (%rcx)       # store to y[i]

    addq    $8, %rdx
    addq    $8, %rcx
    decq    %r12
    jmp     .Laxpy_tail

.Laxpy_tail_done:
    # Now process the remaining elements in chunks of 8
    # Remaining count is a multiple of 8
    andq    $~7, %rdi
    testq   %rdi, %rdi
    jz      .Laxpy_done

    # Broadcast 'a' (in xmm0) to ymm0 for AVX2 operations
    # xmm0 contains the double 'a'. We need to broadcast it to all 8 lanes of ymm0.
    # Step 1: Broadcast the scalar double within xmm0 (to both elements of xmm0)
    #         Use shufpd to duplicate the low element to both elements
    vmovsd  %xmm0, %xmm2        # copy a to xmm2
    vshufpd $1, %xmm2, %xmm2, %xmm2  # broadcast low double to both elements of xmm2
    # Step 2: Move the 128-bit broadcast to the full 256-bit ymm0
    #         Use vinsertf128 to copy xmm2 into the upper part of ymm0
    vmovdqa %xmm2, %xmm0       # Wait, we want to keep xmm0 as 'a'? Actually we already have it.
    # Let's redo: we want ymm0 to have 'a' in all 8 lanes.
    # xmm2 now has 'a' in both lanes (128 bits).
    # Use vinsertf128 to put xmm2 into both low and high 128-bit halves of ymm0.
    vmovdqu %xmm2, %xmm3        # copy to xmm3 (we'll use vinsertf128)
    # Actually, simpler: use vpbroadcastq? No, that's for 64-bit.
    # Let's use a cleaner approach:
    # 1. vshufpd to get xmm2 = [a, a]
    # 2. vmovdqa xmm2, xmm3
    # 3. vinsertf128 $1, xmm3, xmm2, ymm0  -> but syntax in AT&T is vinsertf128 $1, %xmm3, %xmm2, %ymm0
    # Wait, vinsertf128 imm, xmm1, xmm2, ymm: ymm = xmm2 with xmm1 inserted into imm part.
    # We want ymm0 = [a, a, a, a, a, a, a, a]
    # So low 128 bits = [a, a], high 128 bits = [a, a]
    # xmm2 = [a, a] (from shufpd of original a)
    vmovdqa %xmm2, %xmm3        # xmm3 = [a, a]
    vinsertf128 $1, %xmm3, %xmm2, %ymm0  # ymm0 = [a, a, a, a, a, a, a, a]

    # Main loop: process 8 doubles at a time
.Laxpy_main:
    # Load 8 doubles from x
    vmovupd (%rdx), %ymm1
    # Load 8 doubles from y
    vmovupd (%rcx), %ymm2
    # ymm1 = ymm1 * ymm0 (a * x[i..i+7])
    vmulpd  %ymm0, %ymm1, %ymm1
    # ymm1 = ymm1 + ymm2 (a * x[i..i+7] + y[i..i+7])
    vaddpd  %ymm2, %ymm1, %ymm1
    # Store result to y
    vmovupd %ymm1, (%rcx)

    # Advance pointers
    addq    $64, %rdx           # 8 doubles * 8 bytes
    addq    $64, %rcx
    # Decrement remaining count by 8
    subq    $8, %rdi
    # Check if more to do
    testq   %rdi, %rdi
    jnz     .Laxpy_main

.Laxpy_done:
    # Restore callee-saved registers
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size axpy, .-axpy
