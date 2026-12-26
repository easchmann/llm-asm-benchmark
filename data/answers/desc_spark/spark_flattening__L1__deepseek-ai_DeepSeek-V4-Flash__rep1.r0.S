    .text
    .globl spark_flattening
    .type spark_flattening, @function

# void spark_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat

spark_flattening:
    # Save callee-saved registers we will use
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp                # align stack (optional)

    # rdi = n, rsi = q, rdx = flat
    movq %rdi, %r10              # r10 = n (loop counter)
    xorl %r15d, %r15d            # r15 = i (index)

    # Constants we need frequently
    movsd .Lc0_85(%rip), %xmm14  # 0.85
    movsd .Lc0_75(%rip), %xmm15  # 0.75
    movsd .Lc0_25(%rip), %xmm13  # 0.25
    movsd .Lc1_00(%rip), %xmm12  # 1.0
    movsd .Lc1e_99(%rip), %xmm11 # 1e-99

    # r11 = 7*8 = 56 bytes per cell stride
    movl $56, %r11d

.Lloop:
    cmpq %r10, %r15
    jge .Ldone

    # We will compute flat[i] = min over j = i-1,i,i+1 of f_j
    movsd %xmm12, %xmm13        # xmm13 = m (start at 1.0)

    # Precompute base pointers for cell i in q:
    # q_base = q + 7*(i+3) actually but we'll adjust for each j.
    # For j = i-1, i, i+1:
    #   need p[j+1], p[j-1], p[j+2], p[j-2], gamma[j], u[j+1], u[j-1]
    # j uses the same 7-double layout: index = j+3

    # We'll iterate j from -1 to 1 relative to i
    movl $-1, %ebx              # j_rel = -1

.Ljloop:
    # actual j = i + j_rel
    movq %r15, %rax             # rax = i
    addq %rbx, %rax             # rax = j
    # index in q: (j+3)*7 = (j+3)*7
    leaq 3(%rax), %rcx          # j+3
    imulq %r11, %rcx            # (j+3)*56
    addq %rsi, %rcx             # rcx = &q[(j+3)*7] = address of cell j

    # Load needed values:
    # p[j] = (rcx)[4]
    # gamma[j] = (rcx)[5]
    # u[j] = (rcx)[1]
    # p[j+1] from next cell, etc. We'll compute addresses carefully.

    # For p[j-1] = cell (j-1) pressure = address (j-2)
    leaq -2(%rax), %rdx          # j-2
    leaq -1(%rax), %r8           # j-1
    leaq 1(%rax), %r9            # j+1
    leaq 2(%rax), %r12           # j+2

    # Convert to byte offsets:
    # (j-2+3)*56 = (j+1)*56
    # (j-1+3)*56 = (j+2)*56
    # (j+1+3)*56 = (j+4)*56
    # (j+2+3)*56 = (j+5)*56

    # Let's get addresses:
    movq %r8, %rdi              # j-1
    leaq 3(%rdi), %rdi          # j-1+3 = j+2
    imulq %r11, %rdi
    addq %rsi, %rdi             # rdi = &q[(j+2)*56] = cell (j-1)
    movsd 32(%rdi), %xmm0       # p[j-1]  (offset 4*8=32)

    movq %r9, %rdi              # j+1
    leaq 3(%rdi), %rdi          # j+1+3 = j+4
    imulq %r11, %rdi
    addq %rsi, %rdi
    movsd 32(%rdi), %xmm1       # p[j+1]

    # d1 = |p[j+1] - p[j-1]|
    subsd %xmm0, %xmm1          # p[j+1] - p[j-1]
    andpd .Labs_mask(%rip), %xmm1   # abs
    movsd %xmm1, %xmm9          # d1

    # For d2 = |p[j+2] - p[j-2]|
    movq %rdx, %rdi             # j-2 -> +3 => j-1 => offset (j-1+3)*56 = (j+2)*56
    leaq 3(%rdi), %rdi
    imulq %r11, %rdi
    addq %rsi, %rdi
    movsd 32(%rdi), %xmm2       # p[j-2]

    movq %r12, %rdi             # j+2 -> +3 => j+5 => offset (j+5)*56 = (j+8)*56
    leaq 3(%rdi), %rdi
    imulq %r11, %rdi
    addq %rsi, %rdi
    movsd 32(%rdi), %xmm3       # p[j+2]

    subsd %xmm2, %xmm3          # p[j+2] - p[j-2]
    andpd .Labs_mask(%rip), %xmm3   # abs
    movsd %xmm3, %xmm10         # d2

    # beta = d1 / max(d2, 1e-99)
    maxsd %xmm11, %xmm10        # max(d2, 1e-99)
    divsd %xmm10, %xmm9         # beta = d1/max

    # gamma[j] = (rcx)[5] at offset 40 (5*8)
    movsd 40(%rcx), %xmm4       # gamma[j]
    # p[j] = (rcx)[4] at 32
    movsd 32(%rcx), %xmm5       # p[j]

    # z = d1 / (gamma[j] * p[j])
    mulsd %xmm4, %xmm5          # gamma * p
    movsd %xmm9, %xmm6          # beta copy for later (but we need z)
    # z uses d1, so keep d1 in xmm9 and compute z in xmm7
    movsd %xmm9, %xmm7          # z = d1 / (...)
    divsd %xmm5, %xmm7          # z

    # f = max(0, min(1, (0.85 - beta)/(0.85 - 0.75)))
    movsd %xmm14, %xmm8         # 0.85
    subsd %xmm9, %xmm8          # 0.85 - beta
    movsd %xmm14, %xmm5
    subsd %xmm15, %xmm5         # 0.85 - 0.75 = 0.10
    divsd %xmm5, %xmm8          # (0.85-beta)/0.10
    minpd %xmm12, %xmm8         # min(1, val)
    xorps %xmm5, %xmm5          # 0.0
    maxpd %xmm5, %xmm8          # max(0, val) -> f in xmm8

    # Load u[j+1], u[j-1] for condition
    # u is offset 1 (8 bytes)
    # u[j+1] = cell (j+1) offset 8
    movq %r9, %rdi
    leaq 3(%rdi), %rdi
    imulq %r11, %rdi
    addq %rsi, %rdi
    movsd 8(%rdi), %xmm0        # u[j+1]

    movq %r8, %rdi
    leaq 3(%rdi), %rdi
    imulq %r11, %rdi
    addq %rsi, %rdi
    movsd 8(%rdi), %xmm1        # u[j-1]

    ucomisd %xmm1, %xmm0        # compare u[j+1] < u[j-1]?
    jae .Lelse

    # if (u[j+1] < u[j-1]):
    #    f = max(f, min(1, (0.75 - z)/(0.75 - 0.25)))
    movsd %xmm15, %xmm6         # 0.75
    subsd %xmm7, %xmm6          # 0.75 - z
    movsd %xmm15, %xmm5
    subsd %xmm13, %xmm5         # 0.75 - 0.25 = 0.50
    divsd %xmm5, %xmm6          # (0.75 - z)/0.5
    minpd %xmm12, %xmm6         # min(1, val)
    xorps %xmm5, %xmm5
    maxpd %xmm5, %xmm6          # max(0,...)
    maxpd %xmm6, %xmm8          # f = max(f, second)
    jmp .Lcont

.Lelse:
    movsd %xmm12, %xmm8         # f = 1.0

.Lcont:
    # m = min(m, f)
    minpd %xmm8, %xmm13         # m in xmm13

    # next j
    incl %ebx
    cmpl $1, %ebx
    jle .Ljloop

    # store flat[i] = m
    movq %r15, %rax             # i
    movq %rdx, %rdi
    movq %rdi, %rdx             # keep flat pointer
    movsd %xmm13, (%rdx,%rax,8)

    incq %r15
    jmp .Lloop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 16
.Labs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lc0_85:
    .double 0.85
.Lc0_75:
    .double 0.75
.Lc0_25:
    .double 0.25
.Lc1_00:
    .double 1.0
.Lc1e_99:
    .double 1e-99
