    .globl spark_flattening
    .type spark_flattening, @function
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
    movsd $1.0, %xmm15     # m = 1.0

    # j loop: j = i-1, i, i+1
    movq %rcx, %r15
    movq $-1, %rax          # j offset relative to i
.Ljloop:
    # j = i + %rax, where %rax is -1, 0, 1
    # cell j in q: index = (j+3)*7
    # we need j-2, j-1, j, j+1, j+2 as cell indices
    # cell k in q: base = q + 56*(k+3)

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
    movsd %xmm5, %xmm10
    negsd %xmm10, %xmm10
    maxsd %xmm10, %xmm5        # d1 = |p[j+1] - p[j-1]|

    # d2 = |p[j+2] - p[j-2]|
    movsd %xmm4, %xmm6
    subsd %xmm2, %xmm6         # p[j+2] - p[j-2]
    movsd %xmm6, %xmm10
    negsd %xmm10, %xmm10
    maxsd %xmm10, %xmm6        # d2 = |p[j+2] - p[j-2]|

    # Save d1 for later use in z calculation
    movsd %xmm5, %xmm9         # save d1

    # beta = d1 / max(d2, 1e-99)
    movsd $1e-99, %xmm10
    maxsd %xmm10, %xmm6        # xmm6 = max(d2, 1e-99)
    divsd %xmm6, %xmm5         # beta = d1 / max(d2, 1e-99)

    # gamma[j] = q + 56*(j+3) + 40 (offset 5 in cell)
    movsd 40(%rdi), %xmm11     # gamma[j]

    # z = d1 / (gamma[j] * p[j])
    mulsd %xmm0, %xmm11        # gamma[j] * p[j]
    divsd %xmm11, %xmm9        # z = d1 / (gamma[j] * p[j])

    # f = max(0, min(1, (0.85 - beta) / (0.85 - 0.75)))
    # (0.85 - 0.75) = 0.1
    movsd $0.85, %xmm10
    subsd %xmm5, %xmm10        # 0.85 - beta
    movsd $0.1, %xmm11
    divsd %xmm11, %xmm10       # (0.85 - beta) / 0.1
    movsd $1.0, %xmm11
    minsd %xmm11, %xmm10       # min(1, (0.85-beta)/0.1)
    movsd $0.0, %xmm11
    maxsd %xmm11, %xmm10       # f = max(0, min(1, (0.85-beta)/0.1))

    # Check: if u[j+1] < u[j-1]
    # u[k] = x-velocity = offset 1 in cell = 8 bytes from cell base
    # u[j+1] at rdi + 56 + 8 = rdi + 64
    # u[j-1] at rdi - 56 + 8 = rdi - 48

    movsd 64(%rdi), %xmm13     # u[j+1]
    movsd -48(%rdi), %xmm14    # u[j-1]

    cmpsd %xmm14, %xmm13       # compare u[j+1] with u[j-1]
    jge .Lnot_less              # if u[j+1] >= u[j-1]

    # u[j+1] < u[j-1]
    # f = max(f, min(1, (0.75 - z) / (0.75 - 0.25)))
    # (0.75 - 0.25) = 0.5
    movsd $0.75, %xmm11
    subsd %xmm9, %xmm11        # 0.75 - z
    movsd $0.5, %xmm14
    divsd %xmm14, %xmm11       # (0.75 - z) / 0.5
    movsd $1.0, %xmm14
    minsd %xmm14, %xmm11       # min(1, (0.75-z)/0.5)
    maxsd %xmm11, %xmm10       # f = max(f, min(1, (0.75-z)/0.5))
    jmp .Lafter_u

.Lnot_less:
    # u[j+1] >= u[j-1]
    # f = 1
    movsd $1.0, %xmm10

.Lafter_u:
    # m = min(m, f)
    minsd %xmm10, %xmm15       # m = min(m, f)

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
