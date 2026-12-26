    .text
    .globl syrk
    .p2align 4

syrk:
    # rdi = n, rsi = m, rdx = C, rcx = A
    # xmm0 = alpha, xmm1 = beta

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save alpha and beta on stack since we'll use xmm registers
    subq    $16, %rsp
    movsd   %xmm0, 0(%rsp)        # save alpha
    movsd   %xmm1, 8(%rsp)        # save beta

    # Set up pointers
    movq    %rdx, %rbp            # rbp = C base
    movq    %rcx, %r12            # r12 = A base
    movq    %rdi, %r14            # r14 = n
    movq    %rsi, %r15            # r15 = m

    # m_aligned = m & ~3 for vector loop
    andq    $-4, %r13             # r13 = m & ~3 (but we need original m first)
    movq    %r15, %r13
    andq    $-4, %r13             # r13 = m & ~3

    # Strides in bytes
    movq    %r14, %rax
    shlq    $3, %rax               # rax = n * 8
    movq    %rax, %r11             # Can't use r11, not saved. Let me recalculate
    # Actually, let's compute strides on the fly or store them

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

    # Vector part: k from 0 to (m & ~3) - 1, step 4
    movq    %r13, %rax             # rax = k * 8 (byte offset)
    cmpq    $0, %r13               # Check if m_aligned > 0
    jle     .Ldot_scalar_start     # Skip if no vector part

.Lvec_dot:
    vmovupd (%r10, %rax, 1), %ymm0
    vmovupd (%r13, %rax, 1), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $32, %rax              # advance by 4 doubles = 32 bytes
    movq    %r13, %rbx
    shrq    $3, %rbx               # rbx = m_aligned / 8 (in terms of 4-element groups? No)
    # Better: compare rax with m_aligned * 8
    imulq   $8, %rbx               # rbx = m_aligned * 8
    cmpq    %rbx, %rax
    jb      .Lvec_dot

    # Reduce ymm2 to scalar in xmm2
    # ymm2 = [d0, d1, d2, d3]
    vextractf128 $1, %ymm2, %xmm3  # xmm3 = upper half
    vaddpd  %xmm3, %xmm2, %xmm2   # xmm2 = [d0+d2, d1+d3]
    vshufpd $0x55, %xmm2, %xmm2, %xmm3  # xmm3 = [d1+d3, d1+d3]
    vaddsd  %xmm3, %xmm2, %xmm2   # xmm2 = total

.Ldot_scalar_start:
    # Scalar tail
    movq    %r13, %rax             # rax = m_aligned
    cmpq    %r15, %rax
    jge     .Lupdate_c

.Lscalar_dot:
    movsd   (%r10, %rax, 1), %xmm0
    movsd   (%r13, %rax, 1), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    addq    $8, %rax
    cmpq    %r15, %rax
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
