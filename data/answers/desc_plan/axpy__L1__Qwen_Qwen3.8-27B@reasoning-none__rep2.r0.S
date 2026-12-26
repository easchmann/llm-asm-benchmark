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
    push    r12
    push    r13
    push    r14

    # Save xmm6 (callee-saved)
    # After 3 pushes, rsp is 8-byte aligned (was 16-aligned, -24 = 8 mod 16)
    # We'll save xmm6 with vmovsd (8 bytes) to [rsp], then add 8 to keep it simple
    vmovsd  [rsp], xmm6
    add     rsp, 8   # now rsp is 16-byte aligned again

    # Set up our working registers
    mov     r12, rsi      # r12 = x pointer
    mov     r13, rdx      # r13 = y pointer
    mov     r14, rdi      # r14 = n (remaining count)
    vmovsd  xmm6, xmm0    # xmm6 = a (save the scalar multiplier)

    # Main loop: process 4 doubles at a time using AVX
.Lmain_loop:
    cmp     r14, 4
    jl      .Lepilogue    # if n < 4, jump to epilogue

    # Load 4 doubles from x
    vmovupd ymm0, [r12]
    # Load 4 doubles from y
    vmovupd ymm1, [r13]
    # Broadcast a to all 4 lanes
    vmovddup ymm2, xmm6
    # Multiply: ymm3 = x * a
    vmulpd  ymm3, ymm0, ymm2
    # Add: ymm1 = y + a*x
    vaddpd  ymm1, ymm1, ymm3
    # Store back to y
    vmovupd [r13], ymm1

    # Advance pointers and decrement count
    add     r12, 32
    add     r13, 32
    sub     r14, 4
    jmp     .Lmain_loop

.Lepilogue:
    # Scalar loop for remaining 0-3 elements
    # while r14 > 0
    test    r14, r14
    je      .Ldone_epilogue

.Lscalar_loop:
    # y[i] = a * x[i] + y[i]
    vmovsd  xmm0, [r12]       # load x[i]
    vmulsd  xmm0, xmm0, xmm6  # x[i] * a
    vaddsd  xmm0, xmm0, [r13] # + y[i]
    vmovsd  [r13], xmm0       # store y[i]

    add     r12, 8
    add     r13, 8
    dec     r14
    jne     .Lscalar_loop

.Ldone_epilogue:
    # Restore state
    # rsp is currently 16-aligned. We saved xmm6 at what was [rsp] before we did add rsp,8.
    # At that point rsp had been decremented by 24 (3 pushes). So the slot is at rsp - 8 from current? 
    # Let's re-trace:
    #   push r12, r13, r14  => rsp -= 24
    #   vmovsd [rsp], xmm6  => stored at rsp (rsp is now 24 less than original)
    #   add rsp, 8           => rsp is now 16 less than original (16-byte aligned)
    # So the xmm6 value is at [rsp - 8] from current rsp.
    vmovsd  xmm6, [rsp - 8]
    sub     rsp, 8          # back to where it was after the 3 pushes (24 less than original)
    pop     r14
    pop     r13
    pop     r12
    ret

    .size axpy, .-axpy
