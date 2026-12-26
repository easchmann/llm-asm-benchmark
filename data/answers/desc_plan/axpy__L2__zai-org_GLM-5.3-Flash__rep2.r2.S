# axpy: y = a*x + y for double-precision vectors of length n.
# GNU assembler (AT&T syntax), System V x86-64 Linux ABI.
# Uses AVX/AVX2 (256-bit) for the vector main loop, scalar double ops for tail.
#
# Arguments on entry:
#   %rdi  = n          (number of elements, >= 1)
#   %xmm0 = a          (scalar double)
#   %rsi  = x          (const double *, not modified)
#   %rdx  = y          (double *, in-place output)
#
# No callee-saved registers are used, no stack frame, no calls.

    .text
    .globl axpy
    .type axpy, @function
axpy:
    # ymm3 = {a, a, a, a}; register-source vbroadcastsd is an AVX2 instruction.
    vbroadcastsd  %xmm0, %ymm3

    # ---------------- main vector loop: 4 doubles per iteration ----------------
    cmp          $4, %rdi
    jb           .Ltail

.Lvec:
    vmovupd      (%rsi), %ymm1        # ymm1 = x[i..i+3]
    vmovupd      (%rdx), %ymm2        # ymm2 = y[i..i+3]
    vmulpd       %ymm3, %ymm1, %ymm1  # ymm1 = a * x[i..i+3]
    vaddpd       %ymm2, %ymm1, %ymm2  # ymm2 = a*x + y
    vmovupd      %ymm2, (%rdx)        # store result to y
    add          $32, %rsi
    add          $32, %rdx
    sub          $4, %rdi
    cmp          $4, %rdi
    jae          .Lvec                # unsigned compare: loop while 4 elements remain

    # --------------- scalar tail loop: remaining 0..3 elements ----------------
.Ltail:
    test         %rdi, %rdi
    je           .Ldone

.Lscalar_loop:
    vmovsd       (%rsi), %xmm1        # xmm1 = x[i]
    vmovsd       (%rdx), %xmm2        # xmm2 = y[i]
    vmulsd       %xmm0, %xmm1, %xmm1  # xmm1 = a * x[i]
    vaddsd       %xmm2, %xmm1, %xmm2  # xmm2 = a*x[i] + y[i]
    vmovsd       %xmm2, (%rdx)        # store result to y[i]
    add          $8, %rsi
    add          $8, %rdx
    sub          $1, %rdi
    jne          .Lscalar_loop

.Ldone:
    vzeroupper                        # clear upper ymm bits for legacy-SSE callers
    ret

    .size axpy, .-axpy
