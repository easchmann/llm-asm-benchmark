    .section .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx

    # n in rdi, m in rsi, alpha in xmm0, beta in xmm1, C in rdx, A in rcx
    movq    %rsi, %rbx          # rbx = m
    andq    $-4, %rbx           # rbx = m & ~3

    # r9 = pointer to current row of C (starts at C)
    movq    %rdx, %r9
    # r8 = pointer to row 0 of A (starts at A)
    movq    %rcx, %r8

    # i = 0
    xorl    %edi, %edi

.L_outer:
    cmpq    %rdx, %r9           # r9 = C + i*n*8; compare to C to check i < n
    # Actually, let's track i separately for clarity
    # Let me restructure: use r11 for i
    
    # Let me rewrite more carefully
    # I'll use:
    # r11 = i
    # r9 = C + i*n*8 (pointer to row i of C)
    # r8 = A + i*m*8 (pointer to row i of A)
    # r10 = pointer to row j of A
    # rax = k (for dot product loop)
    
    # Let me redo this completely

    .size syrk, .-syrk
    .section .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    # n in rdi, m in rsi, alpha in xmm0, beta in xmm1, C in rdx, A in rcx
    movq    %rsi, %rbx
    andq    $-4, %rbx           # rbx = m & ~3

    # r11 = i = 0
    xorl    %r11d, %r11d

    # r9 = C + 0 = C
    movq    %rdx, %r9

    # r8 = A + 0 = A
    movq    %rcx, %r8

.L_outer:
    cmpq    %rdi, %r11
    jge     .L_done

    # r10 = pointer to row 0 of A (for j=0)
    movq    %rcx, %r10

    # j = 0
    xorl    %r10d, %r10d        # Oops, r10 is already used. Let me use a different register.

    # Let me restart with clearer register assignments:
    # rdi = n (but we'll overwrite it, save it)
    # rsi = m
    # rdx = C
    # rcx = A
    # xmm0 = alpha
    # xmm1 = beta
    # rbx = m & ~3
    # r11 = i
    # r9  = pointer to row i of C
    # r8  = pointer to row i of A
    # r10 = pointer to row j of A
    # rax = j (loop counter for j)
    # rdx reused? No, C is in rdx originally. Let's be careful.

    # Save n and m since we'll use rdi, rsi
    # Actually n is in rdi, m in rsi. We need n for bounds check and stride.

    # Let me redo this properly.

    .size syrk, .-syrk
    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    pushq   %r12

    # Inputs:
    # rdi = n, rsi = m, rdx = C, rcx = A
    # xmm0 = alpha, xmm1 = beta

    # Save n and m
    movq    %rdi, %r12          # r12 = n
    # m is in rsi, we'll use it directly or save to rbx (already m & ~3)

    movq    %rsi, %rbx
    andq    $-4, %rbx           # rbx = m & ~3

    # i = 0
    xorl    %r11d, %r11d

    # C_row_ptr = C
    movq    %rdx, %r9

    # A_row_i_ptr = A
    movq    %rcx, %r8

.L_outer:
    cmpq    %r12, %r11
    jge     .L_done

    # For each j from 0 to i:
    # j = 0
    xorl    %eax, %eax

    # A_row_j_ptr = A (j=0)
    movq    %rcx, %r10

.L_j_loop:
    cmpq    %r11, %rax
    jg      .L_next_i

    # Compute dot product d = sum_{k=0}^{m-1} A_row_i[k] * A_row_j[k]
    # A_row_i is in r8, A_row_j is in r10

    # Vector part: process rbx/4 iterations of 4 doubles each
    vmovapd  %ymm2, %ymm2       # zero ymm2 (or vpxor)
    vpxor    %ymm2, %ymm2, %ymm2

    # k = 0, step by 4, while k < rbx
    xorl    %edx, %edx          # edx = k (in elements, not bytes)

.L_vec_dot:
    cmpl    %ebx, %edx
    jge     .L_scalar_dot

    # Load 4 doubles from A_row_i at offset k*8
    # Load 4 doubles from A_row_j at offset k*8
    # Multiply and accumulate

    leaq    (%r8, %rdx, 8), %r10   # temp: A_row_i + k*8
    leaq    (%r11, %rdx, 8), %r10   # Oops, r11 is i. Let me use different temp regs.

    # This is getting messy. Let me use index-based addressing.

    # Let me restart completely with a clean approach.

    .size syrk, .-syrk
    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Inputs:
    # rdi = n, rsi = m, rdx = C, rcx = A
    # xmm0 = alpha, xmm1 = beta

    # Save values
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %rbx          # rbx = m
    andq    $-4, %rbx           # rbx = m & ~3 (vector part length)

    # Pointers
    movq    %rdx, %r13          # r13 = C base
    movq    %rcx, %r14          # r14 = A base

    # i = 0
    xorl    %r11d, %r11d

.L_outer:
    cmpq    %r12, %r11
    jge     .L_done

    # C_row = C + i * n * 8
    # A_row_i = A + i * m * 8 (but m is original rsi, not rbx)
    # We need original m for stride. Let's save it.

    # Actually, we lost original m. Let me save it.

    .size syrk, .-syrk
    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Inputs:
    # rdi = n, rsi = m, rdx = C, rcx = A
    # xmm0 = alpha, xmm1 = beta

    # Save values
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r15          # r15 = m
    movq    %rsi, %rbx
    andq    $-4, %rbx           # rbx = m & ~3 (number of elements in vector part)

    # Pointers
    movq    %rdx, %r13          # r13 = C base
    movq    %rcx, %r14          # r14 = A base

    # i = 0
    xorl    %r11d, %r11d

.L_outer:
    cmpq    %r12, %r11
    jge     .L_done

    # C_row = C + i * n * 8
    movq    %r11, %rax
    imulq   %r12, %rax
    leaq    (%r13, %rax, 8), %r10   # r10 = pointer to C[i][0]

    # A_row_i = A + i * m * 8
    movq    %r11, %rax
    imulq   %r15, %rax
    leaq    (%r14, %rax, 8), %r15   # r15 = pointer to A[i][0]

    # j = 0, A_row_j = A
    xorl    %eax, %eax
    movq    %r14, %r14           # r14 = pointer to A[j][0], starts at A

.L_j_loop:
    cmpq    %r11, %rax
    jg      .L_next_i

    # Compute dot product d = sum_{k=0}^{m-1} A_row_i[k] * A_row_j[k]
    # A_row_i in r15, A_row_j in r14

    # Vector part
    vpxor   %ymm2, %ymm2, %ymm2

    # k = 0
    xorl    %edx, %edx           # edx = k (element index)

.L_vec_dot:
    cmpl    %ebx, %edx
    jge     .L_scalar_dot

    # Load 4 doubles from r15 + k*8 and r14 + k*8
    vmovupd (%r15, %rdx, 8), %ymm3
    vmulpd  (%r14, %rdx, 8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addl    $4, %edx
    jmp     .L_vec_dot

.L_scalar_dot:
    # Reduce ymm2 to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd     %xmm3, %xmm2, %xmm2
    vshufps    $0x1, %xmm2, %xmm2, %xmm2
    vaddpd     %xmm2, %xmm2, %xmm2

    # Scalar tail: k from rbx to m-1
    movq    %rbx, %rax
.L_scalar_tail:
    cmpq    %r15, %rax
    jge     .L_c_update
    vmovsd  (%r15, %rax, 8), %xmm3
    vmulsd  (%r14, %rax, 8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $1, %rax
    jmp     .L_scalar_tail

.L_c_update:
    # C[i][j] = beta * C[i][j] + alpha * d
    # d is in xmm2
    # C[i][j] is at r10 + j*8 = r10 + rax*8
    leaq    (%r10, %rax, 8), %rdx
    vmulsd  (%rdx), %xmm1, %xmm3    # xmm3 = beta * C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2    # xmm2 = alpha * d
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)

    # Advance j
    addl    $1, %eax
    # Advance A_row_j pointer by m*8
    leaq    (%r14, %r15, 8), %r14
    jmp     .L_j_loop

.L_next_i:
    addq    $1, %r11
    jmp     .L_outer

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %rbx
    vzeroupper
    ret

    .size syrk, .-syrk
