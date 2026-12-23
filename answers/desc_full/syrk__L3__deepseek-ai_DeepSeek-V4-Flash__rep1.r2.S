    .text
    .globl syrk
    .type syrk, @function

syrk:
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # %rdi = n, %rsi = m, %xmm0 = alpha, %xmm1 = beta
    # %rdx = C, %rcx = A

    movq    %rdi, %r8          # r8 = n
    movq    %rsi, %r9          # r9 = m
    movq    %rdx, %r10         # r10 = C (base)
    movq    %rcx, %r11         # r11 = A (base)

    # Preserve n, m, alpha, beta in callee-saved registers
    movq    %r8, %r12          # r12 = n
    movq    %r9, %r13          # r13 = m
    vmovsd  %xmm0, -8(%rsp)    # save alpha (use stack)
    vmovsd  %xmm1, -16(%rsp)   # save beta

    # i = 0
    xorl    %r14d, %r14d       # r14 = i

.Lrow_loop:
    cmpq    %r12, %r14
    jge     .Ldone

    # j = 0
    xorl    %r15d, %r15d       # r15 = j

.Lcol_loop:
    cmpq    %r14, %r15         # if j > i, move to next row
    jg      .Lnext_row

    # Compute C[i][j] address = C + (i*n + j)*8
    movq    %r14, %rax
    imulq   %r12, %rax
    addq    %r15, %rax
    shlq    $3, %rax
    leaq    (%r10,%rax), %rbx  # rbx = &C[i][j]

    # Compute A[i] row start = A + i*m*8
    movq    %r14, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    leaq    (%r11,%rax), %rcx  # rcx = &A[i][0]

    # Compute A[j] row start = A + j*m*8
    movq    %r15, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    leaq    (%r11,%rax), %rdx  # rdx = &A[j][0]

    # Dot product of A[i][*] and A[j][*] length m
    vxorpd  %xmm0, %xmm0, %xmm0    # scalar accumulator = 0.0
    movq    %r13, %rax              # k = 0

    # Vectorized loop processing 4 doubles at a time
    xorl    %r8d, %r8d              # r8 = 0, vector index
    movq    %r13, %r9
    andq    $-4, %r9                # r9 = m & ~3 (floor to multiple of 4)

.Lvec_loop:
    cmpq    %r9, %r8
    jge     .Lvec_done

    vmovupd (%rcx,%r8,8), %ymm1    # A[i][k..k+3]
    vmovupd (%rdx,%r8,8), %ymm2    # A[j][k..k+3]
    vmulpd  %ymm2, %ymm1, %ymm1    # multiply
    vextractf128 $1, %ymm1, %xmm2  # extract upper half
    vaddpd  %xmm2, %xmm1, %xmm1    # add halves
    vhaddpd %xmm1, %xmm1, %xmm1    # horizontal add (correct)
    vaddsd  %xmm1, %xmm0, %xmm0    # accumulate scalar

    addq    $4, %r8
    jmp     .Lvec_loop

.Lvec_done:
    # Handle remainder (m % 4) elements
    movq    %r13, %r9
    andq    $3, %r9                # r9 = m % 4
    movq    %r13, %rax
    subq    %r9, %rax              # start = m - remainder
    xorl    %r8d, %r8d             # offset = 0

.Lrem_loop:
    cmpq    %r9, %r8
    jge     .Lrem_done

    vmovsd  (%rcx,%rax,8), %xmm1   # load A[i][start+r8]
    vmovsd  (%rdx,%rax,8), %xmm2   # load A[j][start+r8]
    vmulsd  %xmm2, %xmm1, %xmm1    # multiply
    vaddsd  %xmm1, %xmm0, %xmm0    # accumulate

    incq    %rax
    incq    %r8
    jmp     .Lrem_loop

.Lrem_done:
    # Now xmm0 = dot product
    # Compute alpha * dot + beta * C[i][j]
    vmovsd  (%rbx), %xmm1          # load C[i][j]
    vmovsd  -16(%rsp), %xmm2       # beta
    vmulsd  %xmm2, %xmm1, %xmm1    # beta * C[i][j]
    vmovsd  -8(%rsp), %xmm2        # alpha
    vmulsd  %xmm2, %xmm0, %xmm0    # alpha * dot
    vaddsd  %xmm1, %xmm0, %xmm0    # alpha*dot + beta*C
    vmovsd  %xmm0, (%rbx)          # store result

    # j++
    incq    %r15
    jmp     .Lcol_loop

.Lnext_row:
    # i++
    incq    %r14
    jmp     .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size syrk, .-syrk
