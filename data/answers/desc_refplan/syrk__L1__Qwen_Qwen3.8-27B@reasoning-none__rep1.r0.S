    .globl syrk
    .text
    .p2align 4
syrk:
    pushq   %rbx
    pushq   %rbp
    movq    %rsi, %rbx
    andq    $-4, %rbx             # rbx = m & ~3

    # Save alpha, beta on stack
    subq    $16, %rsp
    movsd   %xmm0, 0(%rsp)        # alpha
    movsd   %xmm1, 8(%rsp)        # beta

    # Save C base in rbp
    movq    %rdx, %rbp            # rbp = C base

    # r14 = 8*n, r15 = 8*m
    movq    %rdi, %r14
    shlq    $3, %r14
    movq    %rsi, %r15
    shlq    $3, %r15

    # i = 0
    xorq    %rdx, %rdx            # rdx = i
    movq    %rcx, %r8             # r8 = A[i] = A

    .Louter:
    cmpq    %rdi, %rdx
    jge     .Ldone

    # C[i] = rbp + i*8*n
    leaq    (%rbp, %r14, 1), %r9  # Wait, r14 = 8*n, but we need i * 8*n
    # leaq (%rbp, %rdx, 1) won't work directly since r14 is already 8*n
    # C[i] = rbp + rdx * 8*n = rbp + rdx * r14... but r14 is 8*n as a value
    # Actually r14 = 8*n (a byte count), so C[i] = rbp + rdx * r14
    # But that's not a simple lea. Let me use:
    movq    %rdx, %rax
    imulq   %r14, %rax            # rax = i * 8*n
    leaq    (%rbp, %rax, 1), %r9  # r9 = C[i]

    # j from 0 to i
    xorq    %r12, %r12            # r12 = j
    movq    %rcx, %r10            # r10 = A[j] = A + 0*8*m = A

    .Linner:
    cmpq    %rdx, %r12
    ja      .Lnext_i

    # Dot product of A[i] (at r8) and A[j] (at r10), length m
    vzeroall %ymm2
    xorq    %rax, %rax

    testq   %rbx, %rbx
    jz      .Ldot_scalar

    .Lvec:
    vmovupd (%r8, %rax, 1), %ymm0
    vmovupd (%r10, %rax, 1), %ymm1
    vmulpd  %ymm1, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $32, %rax
    cmpq    %rbx, %rax
    jb      .Lvec

    # Reduce ymm2 [a,b,c,d] to scalar
    vmovhps %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2   # [a+c, b+d]
    vshufpd $0x55, %xmm2, %xmm2, %xmm3  # xmm3 = [b+d, b+d]
    vaddsd  %xmm2, %xmm3, %xmm3   # xmm3 = (b+d)+(a+c)
    vcvtsd2siq  # No! Don't convert.
    
    # Store the result for now
    movsd   %xmm3, %xmm2
    vzeroupper

.Ldot_scalar:
    # Scalar tail
    movq    %rbx, %rax
    cmpq    %rsi, %rax
    jae     .Lupdate_c

    .Lscalar:
    movsd   (%r8, %rax, 8), %xmm0
    movsd   (%r10, %rax, 8), %xmm1
    vfmulsd %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    addq    $8, %rax
    cmpq    %rsi, %rax
    jb      .Lscalar

.Lupdate_c:
    # C[i][j] = beta * C[i][j] + alpha * d
    # d is in xmm2
    # C[i][j] is at r9 + j*8
    movq    %r12, %rax
    shlq    $3, %rax              # rax = j*8
    leaq    (%r9, %rax, 1), %r11  # r11 = &C[i][j]

    movsd   8(%rsp), %xmm1        # beta
    movsd   0(%rsp), %xmm0        # alpha
    movsd   (%r11), %xmm3
    vfmulsd %xmm1, %xmm3, %xmm3   # beta * C[i][j]
    vfmulsd %xmm0, %xmm2, %xmm2   # alpha * d
    vaddsd  %xmm2, %xmm3, %xmm3   # sum
    movsd   %xmm3, (%r11)
    vzeroupper

    # Advance j
    incq    %r12
    leaq    (%r10, %r15, 1), %r10 # r10 += 8*m
    jmp     .Linner

.Lnext_i:
    # Advance i
    incq    %rdx
    leaq    (%r8, %r15, 1), %r8   # r8 += 8*m

    jmp     .Louter

.Ldone:
    addq    $16, %rsp
    popq    %rbp
    popq    %rbx
    ret
