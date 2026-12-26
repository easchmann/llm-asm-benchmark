    .text
    .globl spark_flattening
    .type spark_flattening, @function

# void spark_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat

spark_flattening:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %r10              # r10 = n
    xorl %r15d, %r15d            # r15 = i (0..n-1)

    movsd .Lc0_85(%rip), %xmm14  # 0.85
    movsd .Lc0_75(%rip), %xmm15  # 0.75
    movsd .Lc0_25(%rip), %xmm13  # 0.25
    movsd .Lc1_00(%rip), %xmm12  # 1.0
    movsd .Lc1e_99(%rip), %xmm11 # 1e-99

    movl $56, %r11d              # cell stride = 7*8

.Lloop:
    cmpq %r10, %r15
    jge .Ldone

    movsd %xmm12, %xmm13         # m = 1.0

    movl $-1, %ebx               # j_rel = -1

.Ljloop:
    movq %r15, %rax
    addq %rbx, %rax              # rax = j = i + j_rel

    leaq 3(%rax), %rcx
    imulq %r11, %rcx
    addq %rsi, %rcx              # rcx = &q[(j+3)*7]

    # Load gamma[j] and p[j]
    movsd 40(%rcx), %xmm4        # gamma[j]
    movsd 32(%rcx), %xmm5        # p[j]

    # Compute p[j-1], p[j+1] addresses
    leaq -1(%rax), %r8           # r8 = j-1
    leaq 1(%rax), %r9            # r9 = j+1

    # p[j-1] = q[(j-1+3)*7 + 4]
    leaq 2(%r8), %rdi            # j-1+3 = j+2
    imulq %r11, %rdi
    addq %rsi, %rdi
    movsd 32(%rdi), %xmm0        # p[j-1]

    # p[j+1] = q[(j+1+3)*7 + 4]
    leaq 3(%r9), %rdi            # j+1+3 = j+4
    imulq %r11, %rdi
    addq %rsi, %rdi
    movsd 32(%rdi), %xmm1        # p[j+1]

    # d1 = |p[j+1] - p[j-1]|
    subsd %xmm0, %xmm1
    andpd .Labs_mask(%rip), %xmm1
    movsd %xmm1, %xmm9           # d1

    # Compute p[j-2], p[j+2] addresses
    leaq -2(%rax), %rdx          # rdx = j-2
    leaq 2(%rax), %r12           # r12 = j+2

    # p[j-2] = q[(j-2+3)*7 + 4] = q[(j+1)*7 + 4]
    leaq 1(%rdx), %rdi           # j-2+3 = j+1
    imulq %r11, %rdi
    addq %rsi, %rdi
    movsd 32(%rdi), %xmm2        # p[j-2]

    # p[j+2] = q[(j+2+3)*7 + 4] = q[(j+5)*7 + 4]
    leaq 3(%r12), %rdi           # j+2+3 = j+5
    imulq %r11, %rdi
    addq %rsi, %rdi
    movsd 32(%rdi), %xmm3        # p[j+2]

    # d2 = |p[j+2] - p[j-2]|
    subsd %xmm2, %xmm3
    andpd .Labs_mask(%rip), %xmm3
    movsd %xmm3, %xmm10          # d2

    # beta = d1 / max(d2, 1e-99)
    maxsd %xmm11, %xmm10
    divsd %xmm10, %xmm9          # beta in xmm9

    # z = d1 / (gamma[j] * p[j])
    mulsd %xmm4, %xmm5           # gamma * p
    movsd %xmm9, %xmm7
    divsd %xmm5, %xmm7           # z in xmm7

    # f = max(0, min(1, (0.85 - beta)/(0.85 - 0.75)))
    movsd %xmm14, %xmm8          # 0.85
    subsd %xmm9, %xmm8           # 0.85 - beta
    movsd %xmm14, %xmm5
    subsd %xmm15, %xmm5          # 0.85 - 0.75 = 0.10
    divsd %xmm5, %xmm8           # (0.85-beta)/0.10
    minpd %xmm12, %xmm8
    xorps %xmm5, %xmm5
    maxpd %xmm5, %xmm8           # f in xmm8

    # Load u[j+1], u[j-1]
    # u[j+1] = q[(j+1+3)*7 + 1]
    leaq 3(%r9), %rdi
    imulq %r11, %rdi
    addq %rsi, %rdi
    movsd 8(%rdi), %xmm0         # u[j+1]

    # u[j-1] = q[(j-1+3)*7 + 1]
    leaq 2(%r8), %rdi
    imulq %r11, %rdi
    addq %rsi, %rdi
    movsd 8(%rdi), %xmm1         # u[j-1]

    ucomisd %xmm1, %xmm0
    jae .Lelse

    # if (u[j+1] < u[j-1]):
    #    f = max(f, min(1, (0.75 - z)/(0.75 - 0.25)))
    movsd %xmm15, %xmm6          # 0.75
    subsd %xmm7, %xmm6           # 0.75 - z
    movsd %xmm15, %xmm5
    subsd %xmm13, %xmm5          # 0.75 - 0.25 = 0.50
    divsd %xmm5, %xmm6           # (0.75-z)/0.5
    minpd %xmm12, %xmm6
    xorps %xmm5, %xmm5
    maxpd %xmm5, %xmm6
    maxpd %xmm6, %xmm8           # f = max(f, second)
    jmp .Lcont

.Lelse:
    movsd %xmm12, %xmm8          # f = 1.0

.Lcont:
    minpd %xmm8, %xmm13          # m = min(m, f)

    incl %ebx
    cmpl $1, %ebx
    jle .Ljloop

    # store flat[i] = m
    movq %r15, %rax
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
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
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
