# axpy: y = a*x + y for double-precision vectors of length n.
# GNU assembler, AT&T syntax, System V x86-64 Linux ABI.
# Uses AVX (256-bit) for the vector main loop, scalar double ops for tail.
#
# Arguments on entry:
#   RDI  = n          (number of elements, >= 1)
#   XMM0 = a          (scalar double)
#   RSI  = x          (const double *, not modified)
#   RDX  = y          (double *, in-place output)
#
# No callee-saved registers are used, no stack frame, no calls.

    .text
    .globl axpy
    .type axpy, @function
axpy:
    # YMM3 = {a, a, a, a}; vmovddup from XMM is in base AVX.
    vmovddup     ymm3, xmm0

    # ---------------- main vector loop: 4 doubles per iteration ----------------
    cmp          rdi, 4
    jb           .Ltail

.Lvec:
    vmovupd      ymm1, [rsi]        # ymm1 = x[i..i+3]
    vmovupd      ymm2, [rdx]        # ymm2 = y[i..i+3]
    vmulpd       ymm1, ymm1, ymm3   # ymm1 = a * x[i..i+3]
    vaddpd       ymm2, ymm2, ymm1   # ymm2 = a*x + y
    vmovupd      [rdx], ymm2        # store result to y
    add          rsi, 32
    add          rdx, 32
    sub          rdi, 4
    cmp          rdi, 4
    jae          .Lvec              # unsigned compare: loop while 4 elements remain

    # --------------- scalar tail loop: remaining 0..3 elements ----------------
.Ltail:
    test         rdi, rdi
    je           .Ldone

.Lscalar_loop:
    vmovsd       xmm1, [rsi]        # xmm1 = x[i]
    vmovsd       xmm2, [rdx]        # xmm2 = y[i]
    vmulsd       xmm1, xmm1, xmm0   # xmm1 = a * x[i]
    vaddsd       xmm2, xmm2, xmm1   # xmm2 = a*x[i] + y[i]
    vmovsd       [rdx], xmm2        # store result to y[i]
    add          rsi, 8
    add          rdx, 8
    sub          rdi, 1
    jne          .Lscalar_loop

.Ldone:
    vzeroupper                        # clear upper YMM bits for legacy-SSE callers
    ret

    .size axpy, .-axpy
