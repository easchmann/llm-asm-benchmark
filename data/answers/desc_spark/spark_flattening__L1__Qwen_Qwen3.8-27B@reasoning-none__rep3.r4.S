    .globl spark_flattening
    .type spark_flattening, @function

    .section .rodata
    .align 8
.LC_1_0:
    .value 0x3ff0000000000000   # 1.0
.LC_1e_99:
    .value 0x0160000000000000   # 1e-99
.LC_0_85:
    .value 0x3fe5555555555555   # 0.85
.LC_0_1:
    .value 0x3fb999999999999a   # 0.1
.LC_0_0:
    .value 0x0000000000000000   # 0.0
.LC_0_75:
    .value 0x3feccccccccccccd   # 0.75
.LC_0_5:
    .value 0x3fe0000000000000   # 0.5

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
    movsd .LC_1_0(%rip), %xmm15     # m = 1.0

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
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6         # p[j-1] - p[j+1]
    maxsd %xmm6, %xmm5         # d1 = max(p[j+1]-p[j-1], p[j-1]-p[j+1])
    # d1 is in xmm5

    # d2 = |p[j+2] - p[j-2]|
    movsd %xmm4, %xmm6
    subsd %xmm2, %xmm6         # p[j+2] - p[j-2]
    movsd %xmm2, %xmm7
    subsd %xmm4, %xmm7         # p[j-2] - p[j+2]
    maxsd %xmm7, %xmm6         # d2 = max(p[j+2]-p[j-2], p[j-2]-p[j+2])
    # d2 is in xmm6

    # beta = d1 / max(d2, 1e-99)
    movsd .LC_1e_99(%rip), %xmm7  # 1e-99
    maxsd %xmm6, %xmm7           # xmm7 = max(d2, 1e-99)
    movsd %xmm5, %xmm6           # d1 for division
    divsd %xmm7, %xmm6           # beta = d1 / max(d2, 1e-99)
    # beta is in xmm6

    # gamma[j] = q + 56*(j+3) + 40 (offset 5 in cell)
    movsd 40(%rdi), %xmm7     # gamma[j]

    # z = d1 / (gamma[j] * p[j])
    movsd %xmm0, %xmm8        # p[j]
    mulsd %xmm7, %xmm8        # gamma[j] * p[j]
    movsd %xmm5, %xmm7        # d1
    divsd %xmm8, %xmm7        # z = d1 / (gamma[j] * p[j])
    # z is in xmm7

    # f_beta = max(0, min(1, (0.85 - beta) / 0.1))
    movsd .LC_0_85(%rip), %xmm8   # 0.85
    subsd %xmm6, %xmm8           # 0.85 - beta
    movsd .LC_0_1(%rip), %xmm9   # 0.1
    divsd %xmm9, %xmm8           # (0.85 - beta) / 0.1
    movsd .LC_1_0(%rip), %xmm6   # 1.0
    minsd %xmm8, %xmm6           # min(1, (0.85-beta)/0.1)
    movsd .LC_0_0(%rip), %xmm8   # 0.0
    maxsd %xmm6, %xmm8           # f_beta = max(0, min(1, (0.85-beta)/0.1))
    # f_beta is in xmm8

    # Check: if u[j+1] < u[j-1]
    # u[k] = x-velocity = offset 1 in cell = 8 bytes from cell base
    # u[j+1] at rdi + 56 + 8 = rdi + 64
    # u[j-1] at rdi - 56 + 8 = rdi - 48

    movsd 64(%rdi), %xmm6     # u[j+1]
    movsd -48(%rdi), %xmm9    # u[j-1]

    cmpsd %xmm6, %xmm9        # compare u[j-1] with u[j+1]; sets flags if u[j+1] < u[j-1]
    jae .Lelse_branch          # if u[j-1] >= u[j+1], i.e., not (u[j+1] < u[j-1])

    # u[j+1] < u[j-1]
    # f = max(f_beta, min(1, (0.75 - z) / 0.5))
    # z is in xmm7
    movsd .LC_0_75(%rip), %xmm6   # 0.75
    subsd %xmm7, %xmm6           # 0.75 - z
    movsd .LC_0_5(%rip), %xmm7   # 0.5
    divsd %xmm7, %xmm6           # (0.75 - z) / 0.5
    movsd .LC_1_0(%rip), %xmm7   # 1.0
    minsd %xmm6, %xmm7           # min(1, (0.75-z)/0.5)
    maxsd %xmm7, %xmm8           # f = max(f_beta, min(1, (0.75-z)/0.5))
    # f is in xmm8

    jmp .Lafter_f

.Lelse_branch:
    # f = 1
    movsd .LC_1_0(%rip), %xmm8   # f = 1.0

.Lafter_f:
    # m = min(m, f)
    # f is in xmm8
    minsd %xmm8, %xmm15       # m = min(m, f)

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
