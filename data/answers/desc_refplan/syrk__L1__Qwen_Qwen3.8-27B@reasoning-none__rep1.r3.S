    .text
    .globl syrk
    .p2align 4

syrk:
    # rdi = n, rsi = m, rdx = C, rcx = A
    # xmm0 = alpha, xmm1 = beta

    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save alpha and beta on stack
    subq    $16, %rsp
    movsd   %xmm0, 0(%rsp)        # save alpha
    movsd   %xmm1, 8(%rsp)        # save beta

    # Set up pointers
    movq    %rdx, %rbp            # rbp = C base
    movq    %rcx, %r12            # r12 = A base
    movq    %rdi, %r14            # r14 = n
    movq    %rsi, %r15            # r15 = m

    # Compute m_aligned = m & ~3
    movq    %r15, %r13
    andq    $-4, %r13             # r13 = m & ~3

    # Strides in bytes
    movq    %r14, %rax
    shlq    $3, %rax               # rax = n * 8 (stride for C rows)
    movq    %rax, %r11             # Can't use r11, not saved. Let me store differently

    # Actually, let's just compute strides on the fly in the loops

    # i loop
    xorq    %r8, %r8               # r8 = i

.Louter:
    cmpq    %r14, %r8
    jge     .Ldone

    # Compute C[i] pointer: rbp + i * n * 8
    movq    %r8, %rax
    imulq   %r14, %rax
    shlq    $3, %rax
    leaq    (%rbp, %rax, 1), %r9  # r9 = &C[i][0]

    # Compute A[i] pointer: r12 + i * m * 8
    movq    %r8, %rax
    imulq   %r15, %rax
    shlq    $3, %rax
    leaq    (%r12, %rax, 1), %r10 # r10 = &A[i][0]

    # j loop
    xorq    %r11, %r11             # r11 = j

.Linner:
    cmpq    %r8, %r11
    ja      .Lnext_i

    # Compute A[j] pointer: r12 + j * m * 8
    movq    %r11, %rax
    imulq   %r15, %rax
    shlq    $3, %rax
    leaq    (%r12, %rax, 1), %r13 # r13 = &A[j][0]

    # Dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
    # r10 = &A[i][0], r13 = &A[j][0]

    vxorpd  %ymm2, %ymm2, %ymm2   # zero ymm2

    # Vector part: k from 0 to (m_aligned) - 1, step 4
    # We need to iterate k from 0 to m_aligned-1 in steps of 4
    # So number of iterations = m_aligned / 4
    movq    %r13, %rax             # rax will be used as offset
    # Check if m_aligned > 0
    cmpq    $0, %r13               # This is wrong, r13 is the pointer
    # Better: check if m_aligned > 0 directly
    # We have m_aligned in some register... let me use a different approach
    # Store m_aligned in a register
    movq    %rsi, %rax
    andq    $-4, %rax              # rax = m_aligned
    cmpq    $0, %rax
    jle     .Ldot_scalar_start     # Skip if no vector part

    # Set up vector loop
    xorq    %rcx, %rcx             # rcx = offset in bytes, start at 0
    movq    %rax, %rbx             # rbx = m_aligned * 8 (total bytes for vector part)

.Lvec_dot:
    vmovupd (%r10, %rcx, 1), %ymm0
    vmovupd (%r13, %rcx, 1), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $32, %rcx              # advance by 4 doubles = 32 bytes
    cmpq    %rbx, %rcx
    jb      .Lvec_dot

    # Reduce ymm2 to scalar in xmm2
    # ymm2 = [d0, d1, d2, d3]
    vextractf128 $1, %ymm2, %xmm3  # xmm3 = upper half [d2, d3]
    vaddpd  %xmm3, %xmm2, %xmm2   # xmm2 = [d0+d2, d1+d3]
    vshufpd $0x55, %xmm2, %xmm2, %xmm3  # xmm3 = [d1+d3, d1+d3]
    vaddsd  %xmm3, %xmm2, %xmm2   # xmm2 = total

.Ldot_scalar_start:
    # Scalar tail: from k = m_aligned to m-1
    movq    %rsi, %rax             # rax = m
    andq    $-4, %rax              # rax = m_aligned
    cmpq    %rsi, %rax
    jge     .Lupdate_c             # If m_aligned >= m, no scalar part

.Lscalar_dot:
    movsd   (%r10, %rax, 1), %xmm0
    movsd   (%r13, %rax, 1), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    addq    $8, %rax
    cmpq    %rsi, %rax
    jb      .Lscalar_dot

.Lupdate_c:
    # C[i][j] = beta * C[i][j] + alpha * dot
    # C[i][j] is at r9 + j * 8
    movq    %r11, %rax
    shlq    $3, %rax
    leaq    (%r9, %rax, 1), %rbx  # rbx = &C[i][j]

    movsd   8(%rsp), %xmm1        # beta
    movsd   0(%rsp), %xmm0        # alpha
    movsd   (%rbx), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3   # beta * C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2   # alpha * dot
    vaddsd  %xmm2, %xmm3, %xmm3
    movsd   %xmm3, (%rbx)

    vzeroupper

    incq    %r11
    jmp     .Linner

.Lnext_i:
    incq    %r8
    jmp     .Louter

.Ldone:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
