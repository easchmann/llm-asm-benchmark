# spark_rkupdate: x86-64 System V, GNU as (AT&T syntax)
#
# Arguments:
#   rdi = n, rsi = s0, rdx = s, rcx = flux
#   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
#   xmm5 = smalldens, xmm6 = smalle
#
# Scalar SSE2 implementation. Operations follow the specified order.
# Per cell, W[0..4] is staged in a 40-byte stack scratch area.

        .section .rodata
        .p2align 3
.LHalf:
        .double 0.5
.LSignMask:
        .quad 0x8000000000000000

        .text
        .globl spark_rkupdate
        .type  spark_rkupdate, @function
spark_rkupdate:
        testq   %rdi, %rdi
        jle     .Ldone

        subq    $40, %rsp              # scratch: W[0..4]

        # xmm8 = -(dt/dx)
        divsd   %xmm1, %xmm0           # xmm0 = dt/dx
        movsd   .LSignMask(%rip), %xmm14
        xorpd   %xmm14, %xmm0          # xmm0 = -(dt/dx)
        movapd  %xmm0, %xmm8

        # xmm7 = 0.5
        movsd   .LHalf(%rip), %xmm7

        movq    %rsi, %r9              # s0 cell pointer
        movq    %rdx, %r10             # s cell pointer
        movq    %rcx, %r11             # flux left-face pointer (face i)
        movq    %rdi, %r8              # loop counter

.Lloop:
        # Preload rho0 (xmm10) and rho (xmm11)
        movsd   0(%r9), %xmm10
        movsd   0(%r10), %xmm11

        # ---- Phase 1: W[k] for k = 0..4 ----

        # k = 0: U0 = rho0, Us = rho
        movapd  %xmm10, %xmm9
        mulsd   %xmm2, %xmm9           # c1*U0
        movapd  %xmm11, %xmm12
        mulsd   %xmm3, %xmm12          # c2*Us
        addsd   %xmm12, %xmm9
        movsd   40(%r11), %xmm13       # fR[0]
        subsd   0(%r11), %xmm13        # fR[0] - fL[0]
        mulsd   %xmm8, %xmm13          # -(dt/dx) * diff
        mulsd   %xmm4, %xmm13          # c3 * (...)
        addsd   %xmm13, %xmm9
        movsd   %xmm9, 0(%rsp)

        # k = 1: U0 = rho0*vx0, Us = rho*vx
        movsd   8(%r9), %xmm9
        mulsd   %xmm10, %xmm9
        mulsd   %xmm2, %xmm9
        movsd   8(%r10), %xmm12
        mulsd   %xmm11, %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, %xmm9
        movsd   48(%r11), %xmm13
        subsd   8(%r11), %xmm13
        mulsd   %xmm8, %xmm13
        mulsd   %xmm4, %xmm13
        addsd   %xmm13, %xmm9
        movsd   %xmm9, 8(%rsp)

        # k = 2: y-momentum
        movsd   16(%r9), %xmm9
        mulsd   %xmm10, %xmm9
        mulsd   %xmm2, %xmm9
        movsd   16(%r10), %xmm12
        mulsd   %xmm11, %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, %xmm9
        movsd   56(%r11), %xmm13
        subsd   16(%r11), %xmm13
        mulsd   %xmm8, %xmm13
        mulsd   %xmm4, %xmm13
        addsd   %xmm13, %xmm9
        movsd   %xmm9, 16(%rsp)

        # k = 3: z-momentum
        movsd   24(%r9), %xmm9
        mulsd   %xmm10, %xmm9
        mulsd   %xmm2, %xmm9
        movsd   24(%r10), %xmm12
        mulsd   %xmm11, %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, %xmm9
        movsd   64(%r11), %xmm13
        subsd   24(%r11), %xmm13
        mulsd   %xmm8, %xmm13
        mulsd   %xmm4, %xmm13
        addsd   %xmm13, %xmm9
        movsd   %xmm9, 24(%rsp)

        # k = 4: energy
        movsd   32(%r9), %xmm9
        mulsd   %xmm10, %xmm9
        mulsd   %xmm2, %xmm9
        movsd   32(%r10), %xmm12
        mulsd   %xmm11, %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, %xmm9
        movsd   72(%r11), %xmm13
        subsd   32(%r11), %xmm13
        mulsd   %xmm8, %xmm13
        mulsd   %xmm4, %xmm13
        addsd   %xmm13, %xmm9
        movsd   %xmm9, 32(%rsp)

        # ---- Phase 2: primitives and internal energy ----

        # rho' = max(W0, smalldens)  -> xmm0
        movsd   0(%rsp), %xmm0
        maxsd   %xmm5, %xmm0
        movsd   %xmm0, 0(%r10)

        # vx' = W1 / rho'
        movsd   8(%rsp), %xmm1
        divsd   %xmm0, %xmm1
        movsd   %xmm1, 8(%r10)

        # vy' = W2 / rho'
        movsd   16(%rsp), %xmm13
        divsd   %xmm0, %xmm13
        movsd   %xmm13, 16(%r10)

        # vz' = W3 / rho'
        movsd   24(%rsp), %xmm15
        divsd   %xmm0, %xmm15
        movsd   %xmm15, 24(%r10)

        # E' = max(W4 / rho', smalle)  -> xmm1
        movsd   32(%rsp), %xmm1
        divsd   %xmm0, %xmm1
        maxsd   %xmm6, %xmm1
        movsd   %xmm1, 32(%r10)

        # ke = 0.5*(vx'^2 + vy'^2 + vz'^2) -> xmm9
        movsd   8(%r10), %xmm9
        mulsd   %xmm9, %xmm9
        movsd   16(%r10), %xmm10
        mulsd   %xmm10, %xmm10
        addsd   %xmm10, %xmm9
        movsd   24(%r10), %xmm10
        mulsd   %xmm10, %xmm10
        addsd   %xmm10, %xmm9
        mulsd   %xmm7, %xmm9

        # e' = max(E' - ke, smalle)
        subsd   %xmm9, %xmm1
        maxsd   %xmm6, %xmm1
        movsd   %xmm1, 40(%r10)

        # ---- Advance to next cell ----
        addq    $48, %r9
        addq    $48, %r10
        addq    $40, %r11
        decq    %r8
        jnz     .Lloop

        addq    $40, %rsp
.Ldone:
        ret

        .size spark_rkupdate, .-spark_rkupdate

        .section .note.GNU-stack,"",@progbits
