    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# Calling convention (System V AMD64):
# rdi = n
# rsi = m
# xmm0 = alpha
# xmm1 = beta
# rdx = C
# rcx = A

syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $64, %rsp
    
    # Save callee-saved registers
    movq    %rbx, -8(%rbp)
    movq    %r12, -16(%rbp)
    movq    %r13, -24(%rbp)
    movq    %r14, -32(%rbp)
    movq    %r15, -40(%rbp)
    
    # Initialize local variables and pointers
    movq    %rdx, %r8            # r8 = C (pC for the current element C[i*n + j])
    movq    %rcx, %r9            # r9 = A (pA for rows of A, specifically A[i*m + 0])
    movq    %rdi, %r10           # r10 = n
    movq    %rsi, %r11           # r11 = m
    movq    %rdi, %rax           # rax = i (Set i = n, but we will use i as an index counter downwards or use fixed pointers)
    
    # Actually, let's just set a row counter i = 0
    xorl    %r13d, %r13d         # r13 = i = 0
    xorpd   %xmm2, %xmm2
    movsd   %xmm2, -48(%rbp)     # j = 0 (Actually we'll handle j with loop logic)

    # Prepare broadcast vectors
    # Broadcast alpha in all lanes: [alpha, alpha]
    unpcklpd %xmm0, %xmm0        # alpha in both 64-bit parts
    # Broadcast beta in all lanes: [beta, beta]
    unpcklpd %xmm1, %xmm1        # beta in both 64-bit parts
    
    movapd  %xmm0, %xmm15        # xmm15 = [alpha, alpha]
    movapd  %xmm1, %xmm14        # xmm14 = [beta, beta]
    
    # Save n and m to the stack for external loops
    movq    %rdi, -56(%rbp)      # -56(%rbp) = n
    movq    %rsi, -64(%rbp)      # -64(%rbp) = m

.L_loop_i:                       # for (i = 0; i < n; i++)
    movq    -56(%rbp), %r10
    cmpq    %r13, %r10
    jle     .L_ret
    
    # For i-th row, let's adjust pointers.
    # The C row i is C + i*n
    # The A row i is A + i*m
    
    # We need pC_row = rdx + i * n * 8
    # We need pA_row = rcx + i * m * 8
    
    movq    %r13, %rax
    imulq   %r10, %rax           # i * n
    shll    $3, %eax
    leaq    (%rdx, %rax), %r8    # r8 = &C[i][0]
    
    movq    %r13, %rax
    movq    -64(%rbp), %r11
    imulq   %r11, %rax           # i * m
    shll    $3, %eax
    leaq    (%rcx, %rax), %r9    # r9 = &A[i][0]
    
    # Now loop j from 0 to i
    xorl    %r12d, %r12d         # r12 = j = 0

.L_loop_j:                       # for (j = 0; j <= i; j++)
    cmpq    %r12, %r13
    jl      .L_advance_i         # if i < j (actually j > i), finish loop
    # Wait, we want j <= i, so if j > i, break.
    # let's use j as compared to i:
    # cmp i, j; if j > i, exit. jle .L_loop_j_body. ja .L_advance_i
    # Wait, if r12 <= r13, continue.
    
    # Load C[i][j]
    # C[i][j] is at r8 + j*8
    movq    %r12, %rax
    shll    $3, %eax             # j * 8
    movsd   (%r8, %rax), %xmm3   # xmm3 = C[i][j]
    
    # C[i][j] *= beta
    mulsd   %xmm1, %xmm3
    
    # Now loop k from 0 to m
    # We need &A[i][k] = r9 + k*8
    # &A[j][k] = rcx + j*m*8 + k*8 = (rcx + j*m*8) + k*8
    
    movq    %r12, %rax
    movq    -64(%rbp), %r11
    imulq   %r11, %rax           # j * m
    shll    $3, %eax             # j * m * 8
    leaq    (%rcx, %rax), %r14   # r14 = &A[j][0]
    
    xorl    %r15d, %r15d         # k = 0
    movq    -64(%rbp), %r11      # r11 = m

.L_loop_k:
    cmpq    %r15, %r11
    jle     .L_store_c           # if k >= m
    
    movq    %r15, %rax
    shll    $3, %eax             # k * 8
    movsd   (%r9, %rax), %xmm2   # a_ik = A[i][k]
    movsd   (%r14, %rax), %xmm4  # a_jk = A[j][k]
    mulsd   %xmm0, %xmm2         # alpha * a_ik
    mulsd   %xmm4, %xmm2         # alpha * a_ik * a_jk
    addsd   %xmm2, %xmm3         # add to C[i][j]
    
    incq    %r15
    jmp     .L_loop_k

.L_store_c:
    movq    %r12, %rax
    shll    $3, %eax
    movsd   %xmm3, (%r8, %rax)
    
    incq    %r12
    jmp     .L_loop_j

.L_advance_i:
    incq    %r13
    jmp     .L_loop_i

.L_ret:
    movq    -8(%rbp), %rbx
    movq    -16(%rbp), %r12
    movq    -24(%rbp), %r13
    movq    -32(%rbp), %r14
    movq    -40(%rbp), %r15
    movq    %rbp, %rsp
    popq    %rbp
    ret
