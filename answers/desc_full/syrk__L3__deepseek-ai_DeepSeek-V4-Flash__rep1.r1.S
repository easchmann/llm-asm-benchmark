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

    # Save n and m in preserved registers for inner loops
    movq    %r8, %r12          # r12 = n (preserved)
    movq    %r9, %r13          # r13 = m (preserved)

    # Broadcast alpha and beta to 4 doubles
    vbroadcastsd %xmm0, %ymm8   # ymm8 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm1, %ymm9   # ymm9 = [beta, beta, beta, beta]

    # i = 0
    xorl    %r14d, %r14d       # r14 = i (preserved)

.Lrow_loop:
    cmpq    %r12, %r14         # if i >= n, exit
    jge     .Ldone

    # j = 0
    xorl    %r15d, %r15d       # r15 = j (preserved)

.Lcol_loop:
    cmpq    %r14, %r15         # if j > i, move to next row
    jg      .Lnext_row

    # Compute C[i][j] address = C + (i*n + j)*8
    movq    %r14, %rax         # i
    imulq   %r12, %rax         # i*n
    addq    %r15, %rax         # i*n + j
    shlq    $3, %rax           # *8
    leaq    (%r10,%rax), %rbx  # rbx = &C[i][j]

    # Compute A[i] row start = A + i*m*8
    movq    %r14, %rax         # i
    imulq   %r13, %rax         # i*m
    shlq    $3, %rax           # *8
    leaq    (%r11,%rax), %rcx  # rcx = &A[i][0]

    # Compute A[j] row start = A + j*m*8
    movq    %r15, %rax         # j
    imulq   %r13, %rax         # j*m
    shlq    $3, %rax           # *8
    leaq    (%r11,%rax), %rdx  # rdx = &A[j][0]

    # Dot product of A[i][*] and A[j][*] length m
    # Accumulate in ymm10 (4 doubles), then horizontal sum
    vxorps  %ymm10, %ymm10, %ymm10  # zero accumulator
    xorl    %eax, %eax         # k = 0

.Ldot_loop:
    cmpq    %r13, %rax         # if k >= m, exit
    jge     .Ldot_done

    # Process 4 elements at a time
    vmovupd (%rcx,%rax,8), %ymm0   # load A[i][k..k+3]
    vmovupd (%rdx,%rax,8), %ymm1   # load A[j][k..k+3]
    vmulpd  %ymm1, %ymm0, %ymm0   # multiply
    vaddpd  %ymm0, %ymm10, %ymm10 # accumulate

    addq    $4, %rax           # k += 4
    jmp     .Ldot_loop

.Ldot_done:
    # Horizontal sum of ymm10 (4 doubles) into xmm0
    vextractf128 $1, %ymm10, %xmm0    # upper 2 doubles
    vaddpd  %xmm0, %xmm10, %xmm0      # add lower 2 + upper 2
    vunpckhpd %xmm0, %xmm0, %xmm1     # high double
    vaddsd  %xmm1, %xmm0, %xmm0       # add high to low
    vunpcklpd %xmm0, %xmm0, %xmm1     # low double (duplicate)
    # Now xmm0[63:0] contains sum

    # If m < 4, we may have missed some elements. Handle remainder
    movq    %r13, %rax
    andq    $3, %rax           # remainder = m % 4
    je      .Lremainder_done   # if 0, done

    # Process remainder elements
    movq    %r13, %rsi
    subq    %rax, %rsi         # start = m - remainder (mult of 4)
    xorl    %edi, %edi         # offset index

.Lremainder_loop:
    cmpq    %rax, %rdi
    jge     .Lremainder_done

    vmovsd  (%rcx,%rsi,8), %xmm2     # load A[i][start+rdi]
    vmovsd  (%rdx,%rsi,8), %xmm3     # load A[j][start+rdi]
    vmulsd  %xmm3, %xmm2, %xmm2      # multiply
    vaddsd  %xmm2, %xmm0, %xmm0      # add to sum
    incq    %rsi
    incq    %rdi
    jmp     .Lremainder_loop

.Lremainder_done:
    # Compute alpha * dot + beta * C[i][j]
    vmovsd  (%rbx), %xmm1      # load C[i][j]
    vmulsd  %xmm9, %xmm1, %xmm1 # beta * C[i][j]
    vmulsd  %xmm8, %xmm0, %xmm0 # alpha * dot
    vaddsd  %xmm1, %xmm0, %xmm0 # result
    vmovsd  %xmm0, (%rbx)      # store result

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
