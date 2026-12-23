# GNU assembler, AT&T syntax, x86-64 Linux
# System V calling convention:
#   rdi = n
#   rsi = q
#   rdx = flat

    .text
    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    # Arguments:
    #   rdi = n
    #   rsi = q (const double *)
    #   rdx = flat (double *)
    #
    # Memory layout: q holds n+4 cells numbered -2 to n+1
    # Cell i has 7 doubles: density, x-velocity, y-velocity, z-velocity, pressure, gamma, internal_energy
    # q[7*(i+2)+v] is the value v of cell i
    #
    # For cell i (0 <= i < n):
    #   p[i]     = q[7*(i+2)+4]   (pressure)
    #   gamma[i] = q[7*(i+2)+5]   (adiabatic index)
    #   u[i]     = q[7*(i+2)+1]   (x-velocity)
    #
    # Computation for each i:
    #   d1 = |p[i+1] - p[i-1]|
    #   d2 = |p[i+2] - p[i-2]|
    #   b  = d1 / max(d2, 1e-99)
    #   z  = d1 / (gamma[i] * p[i])
    #   a  = max(0, min(1, (0.85 - b) / 0.10))
    #   f  = 1
    #   if u[i+1] < u[i]:
    #       f = max(a, min(1, (0.75 - z) / 0.50))
    #   flat[i] = min(1, f)

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save callee-saved registers we'll use: rbx, r12-r15
    # rdi = n, rsi = q, rdx = flat

    # Load constants into XMM registers
    # 1e-99
    movsd   $.LC1, %xmm1
    # 0.85
    movsd   $.LC2, %xmm2
    # 0.10
    movsd   $.LC3, %xmm3
    # 0.75
    movsd   $.LC4, %xmm4
    # 0.50
    movsd   $.LC5, %xmm5
    # 1.0
    movsd   $.LC6, %xmm6

    # Loop counter
    movq    %rdi, %r14        # r14 = n (loop count)
    testq   %r14, %r14
    je      .Ldone

    # Preload base pointers
    # q pointer for cell -2 is at q[0] (cell index -2 => offset 7*(-2+2) = 0)
    # So cell i (0-based in problem) corresponds to array index i, and memory offset is 7*(i+2)*8
    # Let's define:
    #   q_ptr(i) = rsi + 8 * 7 * (i + 2)
    #   We'll compute offsets relative to rsi.

    # For i = 0:
    #   p[i-2] = p[-2] = q[7*0+4] = rsi + 4*8 = rsi + 32
    #   p[i-1] = p[-1] = q[7*1+4] = rsi + 7*1 + 4*8 = rsi + 7 + 32 = rsi + 39*... wait
    #   Let me recompute: q[7*(i+2)+v]
    #   For cell index j in the array (j goes from 0 to n+3), cell number is j-2
    #   So cell number i is at array index i+2
    #   q[7*(i+2)+v]
    #
    #   p[i] = q[7*(i+2)+4] => offset = 8*(7*(i+2)+4) = 56*(i+2) + 32
    #   u[i] = q[7*(i+2)+1] => offset = 8*(7*(i+2)+1) = 56*(i+2) + 8
    #
    #   For cell i:
    #     p[i-2] offset = 56*(i) + 32
    #     p[i-1] offset = 56*(i+1) + 32
    #     p[i]   offset = 56*(i+2) + 32
    #     p[i+1] offset = 56*(i+3) + 32
    #     p[i+2] offset = 56*(i+4) + 32
    #     u[i]   offset = 56*(i+2) + 8
    #     u[i+1] offset = 56*(i+3) + 8
    #     gamma[i] offset = 56*(i+2) + 40  (7*(i+2)+5, *8 = 56*(i+2)+40)

    # Main loop
    # i from 0 to n-1
    movq    $0, %r13            # r13 = i
.Lloop:
    # Compute base offset for cell i
    # 56*(i+2) = 56*i + 112
    # Let's compute offset = 56*i + 112
    # We'll use lea or compute with imul

    # r12 = 56 * i + 112 (base offset for cell i in q, in bytes for the 7 doubles)
    # Actually, let's just compute each needed offset directly.

    # p[i-2] is at rsi + 56*i + 32
    # p[i-1] is at rsi + 56*(i+1) + 32 = rsi + 56*i + 88
    # p[i]   is at rsi + 56*(i+2) + 32 = rsi + 56*i + 144
    # p[i+1] is at rsi + 56*(i+3) + 32 = rsi + 56*i + 200
    # p[i+2] is at rsi + 56*(i+4) + 32 = rsi + 56*i + 256
    # u[i]   is at rsi + 56*(i+2) + 8  = rsi + 56*i + 120
    # u[i+1] is at rsi + 56*(i+3) + 8  = rsi + 56*i + 176
    # gamma[i] is at rsi + 56*(i+2) + 40 = rsi + 56*i + 152

    # Compute 56*i
    # 56 = 4*14, or just use imul
    movq    %r13, %r12
    salq    $6, %r12            # 64 * i
    subq    %r13, %r12          # 64*i - i = 63*i ... no, 56*i = 64*i - 8*i
    # Let me just do it properly
    movq    %r13, %r12
    imulq   $56, %r12           # r12 = 56*i

    # Now load values
    # p[i-2]
    lea     32(%rsi, %r12), %r15
    movsd   (%r15), %xmm0       # xmm0 = p[i-2]

    # p[i-1]
    lea     88(%rsi, %r12), %r15
    movsd   (%r15), %xmm7       # xmm7 = p[i-1]

    # p[i]
    lea     144(%rsi, %r12), %r15
    movsd   (%r15), %xmm8       # xmm8 = p[i]

    # p[i+1]
    lea     200(%rsi, %r12), %r15
    movsd   (%r15), %xmm9       # xmm9 = p[i+1]

    # p[i+2]
    lea     256(%rsi, %r12), %r15
    movsd   (%r15), %xmm10      # xmm10 = p[i+2]

    # u[i]
    lea     120(%rsi, %r12), %r15
    movsd   (%r15), %xmm11      # xmm11 = u[i]

    # u[i+1]
    lea     176(%rsi, %r12), %r15
    movsd   (%r15), %xmm12      # xmm12 = u[i+1]

    # gamma[i]
    lea     152(%rsi, %r12), %r15
    movsd   (%r15), %xmm13      # xmm13 = gamma[i]

    # d1 = |p[i+1] - p[i-1]|
    #     = |xmm9 - xmm7|
    subsd   %xmm7, %xmm9        # xmm9 = p[i+1] - p[i-1]
    # Take absolute value
    # Use XOR sign bit trick or AND with 0x7FFFFFFF_FFFFFFFF
    movsd   %xmm9, %xmm14
    andpd   $.LC7, %xmm14       # LC7 = mask to clear sign bit: 0x7FFFFFFF_FFFFFFFF
    # xmm14 = d1 = |p[i+1] - p[i-1]|

    # d2 = |p[i+2] - p[i-2]|
    #     = |xmm10 - xmm0|
    subsd   %xmm0, %xmm10       # xmm10 = p[i+2] - p[i-2]
    movsd   %xmm10, %xmm11
    andpd   $.LC7, %xmm11       # xmm11 = d2 = |p[i+2] - p[i-2]|

    # max_d2 = max(d2, 1e-99)
    # maxsd %xmm1 (1e-99), %xmm11
    maxsd   %xmm1, %xmm11       # xmm11 = max(d2, 1e-99)

    # b = d1 / max_d2 = xmm14 / xmm11
    divsd   %xmm11, %xmm14      # xmm14 = b

    # z = d1 / (gamma[i] * p[i]) = xmm14_original... wait, xmm14 is now b
    # We need d1 again. Let me reorganize.

    # Let me restart the computation more carefully.
    # d1 = |p[i+1] - p[i-1]|
    # d2 = |p[i+2] - p[i-2]|
    # max_d2 = max(d2, 1e-99)
    # b = d1 / max_d2
    # z = d1 / (gamma[i] * p[i])
    # a = max(0, min(1, (0.85 - b) / 0.10))
    # f = 1
    # if u[i+1] < u[i]:
    #     f = max(a, min(1, (0.75 - z) / 0.50))
    # flat[i] = min(1, f)

    # Let me use different registers to avoid overwriting d1.
    # xmm0 = p[i-2], xmm7 = p[i-1], xmm8 = p[i], xmm9 = p[i+1], xmm10 = p[i+2]
    # xmm11 = u[i], xmm12 = u[i+1], xmm13 = gamma[i]
    # xmm1 = 1e-99, xmm2 = 0.85, xmm3 = 0.10, xmm4 = 0.75, xmm5 = 0.50, xmm6 = 1.0
    # xmm14, xmm15, xmm0 can be reused for temporaries.

    # d1 = |p[i+1] - p[i-1]| = |xmm9 - xmm7|
    subsd   %xmm7, %xmm0        # xmm0 = p[i+1] - p[i-1]
    movsd   %xmm0, %xmm14
    andpd   $.LC7, %xmm14       # xmm14 = d1

    # d2 = |p[i+2] - p[i-2]| = |xmm10 - xmm8_old|... wait xmm8 is p[i]
    # p[i-2] was in xmm0 originally, but we just overwrote xmm0.
    # Let me reload or use different registers.

    # Let me redo this more carefully with a cleaner register plan.
    # I'll reload what I need.

    # Actually, let me just redo the whole thing in the loop body cleanly.

    # Reload p[i-2] and p[i-1] since we overwrote xmm0
    # Wait, I can just recompute. Let me restart the loop body.

    # Actually I already overwrote xmm0. Let me just reload p[i-2].
    lea     32(%rsi, %r12), %r15
    movsd   (%r15), %xmm15      # xmm15 = p[i-2]

    # d2 = |p[i+2] - p[i-2]| = |xmm10 - xmm15|
    subsd   %xmm15, %xmm15      # xmm15 = p[i+2] - p[i-2]  (reusing xmm15)
    movsd   %xmm15, %xmm11
    andpd   $.LC7, %xmm11       # xmm11 = d2

    # max_d2 = max(d2, 1e-99)
    maxsd   %xmm1, %xmm11       # xmm11 = max(d2, 1e-99)

    # b = d1 / max_d2 = xmm14 / xmm11
    divsd   %xmm11, %xmm14      # xmm14 = b

    # Now compute z = d1 / (gamma[i] * p[i])
    # d1 is in... we need d1 again. d1 = |p[i+1] - p[i-1]|
    # Let me compute it again or save it.
    # I'll just recompute: p[i+1] - p[i-1]
    # p[i+1] is at offset 200+56i, p[i-1] is at offset 88+56i
    lea     88(%rsi, %r12), %r15
    movsd   (%r15), %xmm0       # xmm0 = p[i-1]
    lea     200(%rsi, %r12), %r15
    movsd   (%r15), %xmm7       # xmm7 = p[i+1]
    subsd   %xmm0, %xmm7        # xmm7 = p[i+1] - p[i-1]
    movsd   %xmm7, %xmm7
    andpd   $.LC7, %xmm7        # xmm7 = d1

    # gamma[i] * p[i] = xmm13 * xmm8
    mulsd   %xmm8, %xmm13       # xmm13 = gamma[i] * p[i]

    # z = d1 / (gamma[i] * p[i]) = xmm7 / xmm13
    divsd   %xmm13, %xmm7       # xmm7 = z

    # Now compute a = max(0, min(1, (0.85 - b) / 0.10))
    # b is in xmm14
    # (0.85 - b) = xmm2 - xmm14
    subsd   %xmm14, %xmm14      # xmm14 = 0.85 - b  (reusing xmm14)
    # (0.85 - b) / 0.10 = xmm14 / xmm3
    divsd   %xmm3, %xmm14       # xmm14 = (0.85 - b) / 0.10
    # min(1, (0.85 - b) / 0.10)
    minsd   %xmm6, %xmm14       # xmm14 = min(1, (0.85 - b) / 0.10)
    # max(0, min(...))
    # maxsd with 0.0
    # 0.0 is in xmm... I need to load 0.0 or use a trick
    # Actually, since p and gamma are positive, and the formula involves (0.85-b)/0.1,
    # if b > 0.85, this is negative, so max(0, ...) = 0.
    # If b <= 0.85, this is >= 0, so max(0, ...) = the value.
    # I can just do: if xmm14 < 0, set to 0.
    # Or use maxsd with 0.
    # Let me load 0.0 into a register.
    xorpd   %xmm15, %xmm15      # xmm15 = 0.0
    maxsd   %xmm15, %xmm14      # xmm14 = a = max(0, min(1, (0.85 - b) / 0.10))

    # Now check if u[i+1] < u[i]
    # u[i+1] = xmm12, u[i] = xmm11... wait, xmm11 was overwritten to d2.
    # Let me reload u[i] and u[i+1].
    lea     120(%rsi, %r12), %r15
    movsd   (%r15), %xmm11      # xmm11 = u[i]
    lea     176(%rsi, %r12), %r15
    movsd   (%r15), %xmm12      # xmm12 = u[i+1]

    # if u[i+1] < u[i]:
    #   f = max(a, min(1, (0.75 - z) / 0.50))
    # else:
    #   f = 1
    # flat[i] = min(1, f)

    # Let's compute the conditional part.
    # Compare u[i+1] < u[i]
    comisd  %xmm11, %xmm12      # compare u[i+1] with u[i]
    # If u[i+1] < u[i], then set flag
    jae     .Lno_update          # If u[i+1] >= u[i], skip the update

    # f_candidate = min(1, (0.75 - z) / 0.50)
    # z is in xmm7
    # (0.75 - z) = xmm4 - xmm7
    subsd   %xmm7, %xmm7        # xmm7 = 0.75 - z
    divsd   %xmm5, %xmm7        # xmm7 = (0.75 - z) / 0.50
    minsd   %xmm6, %xmm7        # xmm7 = min(1, (0.75 - z) / 0.50)

    # f = max(a, f_candidate) = max(xmm14, xmm7)
    maxsd   %xmm7, %xmm14       # xmm14 = f = max(a, min(1, (0.75 - z) / 0.50))

    jmp     .Lstore_flat

.Lno_update:
    # f = 1
    movsd   %xmm6, %xmm14       # xmm14 = f = 1.0

.Lstore_flat:
    # flat[i] = min(1, f) = min(1, xmm14)
    minsd   %xmm6, %xmm14       # xmm14 = min(1, f)

    # Store to flat[i] = rdx + 8*i
    movq    %r13, %r12
    salq    $3, %r12            # r12 = 8*i
    movsd   %xmm14, (%rdx, %r12)

    # Next iteration
    incq    %r13
    cmpq    %r14, %r13
    jl      .Lloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.LC1:
    .double 1e-99
.LC2:
    .double 0.85
.LC3:
    .double 0.10
.LC4:
    .double 0.75
.LC5:
    .double 0.50
.LC6:
    .double 1.0
.LC7:
    .quad 0x7FFFFFFFFFFFFFFF    # Mask to clear sign bit for double

    .size ni_flattening, .-ni_flattening
