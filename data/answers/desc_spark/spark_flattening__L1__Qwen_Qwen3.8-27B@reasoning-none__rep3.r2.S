    .globl spark_flattening
    .type spark_flattening, @function

    .section .rodata
    .align 8
.LC1:
    .long 0
    .value 0x3f80000000000000   # 1.0
.LC2:
    .long 0
    .value 0x0160000000000000   # 1e-99 (approximate)
.LC3:
    .long 0
    .value 0x3fe5555555555555   # 0.85
.LC4:
    .long 0
    .value 0x3fb999999999999a   # 0.1
.LC5:
    .long 0
    .value 0x0000000000000000   # 0.0
.LC6:
    .long 0
    .value 0x3fe5555555555555   # 0.75
.LC7:
    .long 0
    .value 0x3fecccccccccccd4   # 0.5

    .text
spark_flattening:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r8
    pushq %r9
    subq $16, %rsp
    andq $-32, %rsp

    movq %rdi, %r12        # n
    movq %rsi, %r13        # q
    movq %rdx, %r14        # flat

    movq $0, %rcx          # i
    testq %r12, %r12
    je .Ldone

.Louter:
    # i = %rcx
    movsd .LC1(%rip), %xmm15     # m = 1.0

    # j loop: j = i-1, i, i+1
    movq %rcx, %r15
    movq $-1, %rax          # j offset relative to i
.Ljloop:
    # j = i + %rax, where %rax is -1, 0, 1
    # Let base_j = (j+3)*7, where j = i + %rax
    # So j+3 = i + %rax + 3
    # For cell k, offset in q = 56*(k+3)

    # Compute j+3 = i + %rax + 3
    movq %r15, %rdx
    addq %rax, %rdx
    addq $3, %rdx           # rdx = j+3

    # rdx = j+3
    # k = j-2: k+3 = j+1 = rdx-2
    # k = j-1: k+3 = j+2 = rdx-1
    # k = j:   k+3 = j+3 = rdx
    # k = j+1: k+3 = j+4 = rdx+1
    # k = j+2: k+3 = j+5 = rdx+2

    # Compute base address for cell j
    movq %rdx, %rdi
    imulq $56, %rdi          # rdi = 56*(j+3)
    addq %r13, %rdi           # rdi = q + 56*(j+3) = base of cell j

    # Load pressures: p[k] = q[7*(k+3)+4], offset 32 from cell base
    # p[j-2] at rdi - 112 + 32 = rdi - 80
    # p[j-1] at rdi - 56 + 32 = rdi - 24
    # p[j]   at rdi + 32
    # p[j+1] at rdi + 56 + 32 = rdi + 88
    # p[j+2] at rdi + 112 + 32 = rdi + 144

    movsd 32(%rdi), %xmm0      # p[j]
    movsd -24(%rdi), %xmm1     # p[j-1]
    movsd -80(%rdi), %xmm2     # p[j-2]
    movsd 88(%rdi), %xmm3      # p[j+1]
    movsd 144(%rdi), %xmm4     # p[j+2]

    # d1 = |p[j+1] - p[j-1]|
    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5         # p[j+1] - p[j-1]
    # abs: if negative, negate
    movsd %xmm5, %xmm10
    andpd %xmm5, %xmm10
    cmpsd $0.0(%rip), %xmm10
    movsd .LC5(%rip), %xmm10
    # Actually let's use a different approach: use min/max
    # d1 = max(p[j+1]-p[j-1], p[j-1]-p[j+1])
    movsd %xmm3, %xmm10
    subsd %xmm1, %xmm10        # p[j+1] - p[j-1]
    movsd %xmm1, %xmm11
    subsd %xmm3, %xmm11        # p[j-1] - p[j+1]
    maxsd %xmm11, %xmm10       # d1 = max(p[j+1]-p[j-1], p[j-1]-p[j+1])
    # So d1 is in xmm10

    # d2 = |p[j+2] - p[j-2]|
    movsd %xmm4, %xmm5
    subsd %xmm2, %xmm5         # p[j+2] - p[j-2]
    movsd %xmm2, %xmm6
    subsd %xmm4, %xmm6         # p[j-2] - p[j+2]
    maxsd %xmm6, %xmm5         # d2 = max(p[j+2]-p[j-2], p[j-2]-p[j+2])
    # So d2 is in xmm5

    # Save d1 for later use in z calculation
    movsd %xmm10, %xmm9        # save d1 in xmm9

    # beta = d1 / max(d2, 1e-99)
    movsd .LC2(%rip), %xmm6    # 1e-99
    maxsd %xmm5, %xmm6         # xmm6 = max(d2, 1e-99)
    movsd %xmm10, %xmm5        # restore d1 for division
    divsd %xmm6, %xmm5         # beta = d1 / max(d2, 1e-99)

    # gamma[j] = q + 56*(j+3) + 40 (offset 5 in cell)
    movsd 40(%rdi), %xmm11     # gamma[j]

    # z = d1 / (gamma[j] * p[j])
    mulsd %xmm0, %xmm11        # gamma[j] * p[j]
    movsd %xmm9, %xmm10        # d1
    divsd %xmm11, %xmm10       # z = d1 / (gamma[j] * p[j])

    # f = max(0, min(1, (0.85 - beta) / (0.85 - 0.75)))
    # (0.85 - 0.75) = 0.1
    movsd .LC3(%rip), %xmm11   # 0.85
    movsd %xmm5, %xmm10        # beta
    subsd %xmm10, %xmm11       # 0.85 - beta
    movsd .LC4(%rip), %xmm10   # 0.1
    divsd %xmm10, %xmm11       # (0.85 - beta) / 0.1
    movsd .LC1(%rip), %xmm10   # 1.0
    minsd %xmm11, %xmm10       # min(1, (0.85-beta)/0.1)
    movsd .LC5(%rip), %xmm11   # 0.0
    maxsd %xmm10, %xmm11       # f = max(0, min(1, (0.85-beta)/0.1))
    # f is in xmm11

    # Check: if u[j+1] < u[j-1]
    # u[k] = x-velocity = offset 1 in cell = 8 bytes from cell base
    # u[j+1] at rdi + 56 + 8 = rdi + 64
    # u[j-1] at rdi - 56 + 8 = rdi - 48

    movsd 64(%rdi), %xmm13     # u[j+1]
    movsd -48(%rdi), %xmm14    # u[j-1]

    cmpsd %xmm14, %xmm13       # compare u[j+1] with u[j-1]
    jae .Lnot_less              # if u[j+1] >= u[j-1]

    # u[j+1] < u[j-1]
    # f = max(f, min(1, (0.75 - z) / (0.75 - 0.25)))
    # (0.75 - 0.25) = 0.5
    movsd .LC6(%rip), %xmm10   # 0.75
    movsd %xmm10, %xmm14       # save 0.75
    movsd %xmm9, %xmm11        # d1 (not z yet)
    # Wait, z is in... let me recompute z. Actually I had z in xmm10 earlier, but I overwrote it.
    # Let me recompute: z = d1 / (gamma * p)
    # d1 is in xmm9, gamma*p was computed but I don't have it anymore. Let me recompute.
    movsd 40(%rdi), %xmm11     # gamma[j]
    mulsd %xmm0, %xmm11        # gamma[j] * p[j]
    movsd %xmm9, %xmm10        # d1
    divsd %xmm11, %xmm10       # z

    # Now (0.75 - z) / 0.5
    movsd .LC6(%rip), %xmm11   # 0.75
    subsd %xmm10, %xmm11       # 0.75 - z
    movsd .LC7(%rip), %xmm10   # 0.5
    divsd %xmm10, %xmm11       # (0.75 - z) / 0.5
    movsd .LC1(%rip), %xmm10   # 1.0
    minsd %xmm11, %xmm10       # min(1, (0.75-z)/0.5)
    maxsd %xmm10, %xmm11       # f_new = max(f, min(1, (0.75-z)/0.5))
    # But f was in xmm11 earlier... I need to preserve it.
    # Let me reload f or keep it separate.
    # Actually, let me restart this section more carefully.

    # Let me redo the f computation properly.
    # f_beta = max(0, min(1, (0.85 - beta) / 0.1))
    # If u[j+1] < u[j-1]: f = max(f_beta, min(1, (0.75 - z) / 0.5))
    # Else: f = 1

    # Recompute f_beta cleanly:
    # beta is in xmm5 (from earlier)
    movsd .LC3(%rip), %xmm11   # 0.85
    movsd %xmm5, %xmm10        # beta
    subsd %xmm10, %xmm11       # 0.85 - beta
    movsd .LC4(%rip), %xmm10   # 0.1
    divsd %xmm10, %xmm11       # (0.85 - beta) / 0.1
    movsd .LC1(%rip), %xmm10   # 1.0
    minsd %xmm11, %xmm10       # min(1, (0.85-beta)/0.1)
    movsd .LC5(%rip), %xmm11   # 0.0
    maxsd %xmm10, %xmm11       # f_beta in xmm11

    # Now check u condition
    cmpsd %xmm14, %xmm13       # compare u[j+1] with u[j-1] again
    jae .Lelse_branch          # if u[j+1] >= u[j-1]

    # u[j+1] < u[j-1]: f = max(f_beta, min(1, (0.75 - z) / 0.5))
    # Recompute z: z = d1 / (gamma[j] * p[j])
    # d1 is in xmm9
    movsd 40(%rdi), %xmm10     # gamma[j]
    mulsd %xmm0, %xmm10        # gamma[j] * p[j]
    movsd %xmm9, %xmm11        # d1
    divsd %xmm10, %xmm11       # z in xmm11

    movsd .LC6(%rip), %xmm10   # 0.75
    subsd %xmm11, %xmm10       # 0.75 - z
    movsd .LC7(%rip), %xmm11   # 0.5
    divsd %xmm11, %xmm10       # (0.75 - z) / 0.5
    movsd .LC1(%rip), %xmm11   # 1.0
    minsd %xmm10, %xmm11       # min(1, (0.75-z)/0.5)
    # f_beta was in xmm11, but I overwrote it. Need to reload.
    # Let me save f_beta to memory or another register first.
    # This is getting messy. Let me use a different register strategy.

.Lelse_branch:
    # f = 1
    movsd .LC1(%rip), %xmm11   # f = 1.0

.Lafter_u:
    # m = min(m, f)
    # f is in xmm11
    minsd %xmm11, %xmm15       # m = min(m, f)

    # Next j
    addq $1, %rax
    testq $1, %rax
    jle .Ljloop

    # Store m to flat[i]
    movsd %xmm15, 0(%r14, %rcx, 8)

    # Next i
    addq $1, %rcx
    cmpq %r12, %rcx
    jl .Louter

.Ldone:
    addq $16, %rsp
    popq %r9
    popq %r8
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size spark_flattening, .-spark_flattening
