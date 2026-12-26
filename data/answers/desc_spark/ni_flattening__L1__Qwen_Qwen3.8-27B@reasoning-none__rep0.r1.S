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
    # 0.0
    xorpd   %xmm0, %xmm0

    # Loop counter
    movq    %rdi, %r14        # r14 = n (loop count)
    testq   %r14, %r14
    je      .Ldone

    # Main loop
    # i from 0 to n-1
    movq    $0, %r13            # r13 = i

.Lloop:
    # Compute 56*i
    movq    %r13, %r12
    imulq   $56, %r12           # r12 = 56*i

    # Load values
    # p[i-2] at offset 56*i + 32
    lea     32(%rsi, %r12), %r15
    movsd   (%r15), %xmm8       # xmm8 = p[i-2]

    # p[i-1] at offset 56*i + 88
    lea     88(%rsi, %r12), %r15
    movsd   (%r15), %xmm9       # xmm9 = p[i-1]

    # p[i] at offset 56*i + 144
    lea     144(%rsi, %r12), %r15
    movsd   (%r15), %xmm10      # xmm10 = p[i]

    # p[i+1] at offset 56*i + 200
    lea     200(%rsi, %r12), %r15
    movsd   (%r15), %xmm11      # xmm11 = p[i+1]

    # p[i+2] at offset 56*i + 256
    lea     256(%rsi, %r12), %r15
    movsd   (%r15), %xmm12      # xmm12 = p[i+2]

    # u[i] at offset 56*i + 120
    lea     120(%rsi, %r12), %r15
    movsd   (%r15), %xmm13      # xmm13 = u[i]

    # u[i+1] at offset 56*i + 176
    lea     176(%rsi, %r12), %r15
    movsd   (%r15), %xmm14      # xmm14 = u[i+1]

    # gamma[i] at offset 56*i + 152
    lea     152(%rsi, %r12), %r15
    movsd   (%r15), %xmm15      # xmm15 = gamma[i]

    # d1 = |p[i+1] - p[i-1]|
    # p[i+1] is in xmm11, p[i-1] is in xmm9
    movsd   %xmm11, %xmm7       # xmm7 = p[i+1]
    subsd   %xmm9, %xmm7        # xmm7 = p[i+1] - p[i-1]
    andpd   $.LC7, %xmm7        # xmm7 = d1 = |p[i+1] - p[i-1]|

    # d2 = |p[i+2] - p[i-2]|
    # p[i+2] is in xmm12, p[i-2] is in xmm8
    movsd   %xmm12, %xmm6       # xmm6 = p[i+2]
    subsd   %xmm8, %xmm6        # xmm6 = p[i+2] - p[i-2]
    andpd   $.LC7, %xmm6        # xmm6 = d2 = |p[i+2] - p[i-2]|

    # max_d2 = max(d2, 1e-99)
    # xmm1 has 1e-99
    maxsd   %xmm1, %xmm6        # xmm6 = max(d2, 1e-99)

    # b = d1 / max_d2
    # d1 is in xmm7, max_d2 is in xmm6
    movsd   %xmm7, %xmm5        # xmm5 = d1 (temp)
    divsd   %xmm6, %xmm5        # xmm5 = b = d1 / max(d2, 1e-99)

    # z = d1 / (gamma[i] * p[i])
    # gamma[i] is in xmm15, p[i] is in xmm10
    mulsd   %xmm10, %xmm15      # xmm15 = gamma[i] * p[i]
    movsd   %xmm7, %xmm4        # xmm4 = d1 (temp)
    divsd   %xmm15, %xmm4       # xmm4 = z = d1 / (gamma[i] * p[i])

    # a = max(0, min(1, (0.85 - b) / 0.10))
    # b is in xmm5
    movsd   %xmm2, %xmm3        # xmm3 = 0.85
    subsd   %xmm5, %xmm3        # xmm3 = 0.85 - b
    movsd   $.LC3, %xmm2        # xmm2 = 0.10
    divsd   %xmm2, %xmm3        # xmm3 = (0.85 - b) / 0.10
    movsd   $.LC6, %xmm2        # xmm2 = 1.0
    minsd   %xmm2, %xmm3        # xmm3 = min(1, (0.85 - b) / 0.10)
    maxsd   %xmm0, %xmm3        # xmm3 = a = max(0, min(1, (0.85 - b) / 0.10))

    # Check if u[i+1] < u[i]
    # u[i+1] is in xmm14, u[i] is in xmm13
    comisd  %xmm13, %xmm14      # compare u[i+1] with u[i]
    jae     .Lno_update          # If u[i+1] >= u[i], skip the update

    # f = max(a, min(1, (0.75 - z) / 0.50))
    # z is in xmm4, a is in xmm3
    movsd   $.LC4, %xmm2        # xmm2 = 0.75
    subsd   %xmm4, %xmm2        # xmm2 = 0.75 - z
    movsd   $.LC5, %xmm1        # xmm1 = 0.50 (overwrites 1e-99, but we're done with it)
    divsd   %xmm1, %xmm2        # xmm2 = (0.75 - z) / 0.50
    movsd   $.LC6, %xmm1        # xmm1 = 1.0
    minsd   %xmm1, %xmm2        # xmm2 = min(1, (0.75 - z) / 0.50)
    maxsd   %xmm2, %xmm3        # xmm3 = f = max(a, min(1, (0.75 - z) / 0.50))
    jmp     .Lstore_flat

.Lno_update:
    # f = 1
    movsd   $.LC6, %xmm3        # xmm3 = f = 1.0

.Lstore_flat:
    # flat[i] = min(1, f)
    movsd   $.LC6, %xmm2        # xmm2 = 1.0
    minsd   %xmm2, %xmm3        # xmm3 = min(1, f)

    # Store to flat[i] = rdx + 8*i
    movq    %r13, %r12
    salq    $3, %r12            # r12 = 8*i
    movsd   %xmm3, (%rdx, %r12)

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
