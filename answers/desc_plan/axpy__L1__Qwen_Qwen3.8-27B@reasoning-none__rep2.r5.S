# void axpy(long n, double a, const double *x, double *y)
# System V AMD64 ABI:
#   rdi = n
#   xmm0 = a
#   rsi = x
#   rdx = y

    .text
    .globl axpy
    .type axpy, @function

axpy:
    # Save callee-saved registers we will use
    push    %r12
    push    %r13
    push    %r14

    # Save xmm6 (callee-saved)
    # After 3 pushes, rsp is 8-byte aligned
    vmovsd  %xmm6, (%rsp)

    # Set up our working registers
    mov     %rsi, %r12      # r12 = x pointer
    mov     %rdx, %r13      # r13 = y pointer
    mov     %rdi, %r14      # r14 = n (remaining count)
    vmovsd  %xmm0, %xmm6    # xmm6 = a (save the scalar multiplier)

    # Main loop: process 4 doubles at a time using AVX
.Lmain_loop:
    cmp     $4, %r14
    jl      .Lepilogue    # if n < 4, jump to epilogue

    # Load 4 doubles from x
    vmovupd (%r12), %ymm0
    # Load 4 doubles from y
    vmovupd (%r13), %ymm1
    # Broadcast a to all 4 lanes
    # Use vextractf128 to get low 128 bits of ymm6 (which was loaded with vmovsd,
    # so the upper bits may be undefined but we only care about low 64 bits for vmovddup)
    # Actually, vmovddup can take a 128-bit source. We need to ensure ymm6's low 128 bits
    # have 'a' in the low 64 bits. Since we did vmovsd %xmm0, %xmm6, the xmm6 register
    # (low 128 bits of ymm6) contains 'a' in the low 64 bits.
    # vmovddup ymm2, xmm6 is valid AVX syntax.
    vmovddup %xmm6, %ymm2
    # Multiply: ymm3 = x * a
    vmulpd  %ymm2, %ymm0, %ymm3
    # Add: ymm1 = y + a*x
    vaddpd  %ymm3, %ymm1, %ymm1
    # Store back to y
    vmovupd %ymm1, (%r13)

    # Advance pointers and decrement count
    add     $32, %r12
    add     $32, %r13
    sub     $4, %r14
    jmp     .Lmain_loop

.Lepilogue:
    # Scalar loop for remaining 0-3 elements
    # while r14 > 0
    test    %r14, %r14
    je      .Ldone_epilogue

.Lscalar_loop:
    # y[i] = a * x[i] + y[i]
    vmovsd  (%r12), %xmm0       # load x[i]
    vmulsd  %xmm6, %xmm0, %xmm0 # a * x[i]
    vaddsd  (%r13), %xmm0, %xmm0 # + y[i]
    vmovsd  %xmm0, (%r13)       # store y[i]

    add     $8, %r12
    add     $8, %r13
    dec     %r14
    jne     .Lscalar_loop

.Ldone_epilogue:
    # Restore state
    vmovsd  (%rsp), %xmm6
    add     $8, %rsp
    pop     %r14
    pop     %r13
    pop     %r12
    ret

    .size axpy, .-axpy
