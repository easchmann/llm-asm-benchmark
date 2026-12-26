.section .rodata
.align 32
pd_two:     .double 2.0, 2.0, 2.0, 2.0
pd_one:     .double 1.0, 1.0, 1.0, 1.0
pd_half:    .double 0.5, 0.5, 0.5, 0.5

.section .text
.align 32
.globl syrk
.type syrk, @function
syrk:
    # System V AMD64 ABI:
    # RDI = n, RSI = m, XMM0 = alpha, XMM1 = beta
    # RDX = C, RCX = A
    # We must preserve RBX, RBP, R12-R15

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14        # n
    movq    %rsi, %r15        # m
    movq    %rdx, %r12        # C
    movq    %rcx, %r13        # A

    # Broadcast alpha and beta to all lanes of YMM registers
    vbroadcastsd  %xmm0, %ymm4    # ymm4 = alpha
    vbroadcastsd  %xmm1, %ymm5    # ymm5 = beta

    # Precompute constants
    vmovapd   pd_two(%rip), %ymm14    # 2.0
    vmovapd   pd_one(%rip), %ymm13    # 1.0
    vmovapd   pd_half(%rip), %ymm12   # 0.5

    testq   %r15, %r15
    jz      .L_no_m

    xorq    %rdi, %rdi        # i = 0

.L_outer_i:
    # Load beta * C[i][0..i] for j=0..i
    # We'll process j in chunks of 4.
    xorq    %rsi, %rsi        # j = 0
    leaq    (%r12,%rdi,8), %rax   # base address of C[i][0]
    # Actually C[i][j] is at C + i*n + j. n in r14.
    leaq    (%r12,%rdi,8), %rbp   # This is wrong. Correct: C + i*n*8.
    imulq   %r14, %rdi, %rax      # rax = i * n
    leaq    (%r12,%rax,8), %rbp   # rbp = &C[i][0]

    # We'll accumulate dot products for 4 j's at a time.
    # For each chunk of 4 j's, we need 4 accumulators.
    # Since i goes up to n-1, and j <= i, we can process 4 j's per iteration.

    vxorpd    %ymm6, %ymm6, %ymm6     # acc0
    vxorpd    %ymm7, %ymm7, %ymm7     # acc1
    vxorpd    %ymm8, %ymm8, %ymm8     # acc2
    vxorpd    %ymm9, %ymm9, %ymm9     # acc3
    # But we need separate accumulators for each j. We'll use a loop over k.

    # Pointer to A[i][0]
    imulq   %r15, %rdi, %rax      # rax = i * m
    leaq    (%r13,%rax,8), %r8    # r8 = &A[i][0]

    movq    %r15, %rcx            # m
    shrq    $3, %rcx              # m/8 (since we process 8 k's per iter? Let's do 4 k's per iter with YMM)
    # Actually YMM holds 4 doubles. We'll process 4 k per iteration.
    movq    %r15, %rcx
    andq    $~3, %rcx             # round down to multiple of 4
    jz      .L_k_remainder_init

    xorq    %rax, %rax            # k = 0
.L_k_loop4:
    vmovupd   (%r8,%rax,8), %ymm0     # A[i][k..k+3]
    # For j loop, we need to multiply by A[j][k..k+3] for each j.
    # But we are inside i loop, and we want to compute for all j <= i.
    # This is the classic SYRK: C = beta*C + alpha*A*A^T.
    # We are computing row i of C: C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k].
    # For a fixed i, we can load A[i][k] once and multiply with A[j][k] for all j.
    # We can vectorize over j: process 4 j's at a time.
    # So we need to load 4 consecutive j rows' k elements.
    # But j rows are not contiguous in memory for fixed k. They are separated by n.
    # This makes vectorization over j difficult.

    # Alternative: vectorize over k. For each j, accumulate dot product.
    # Since we have many j's (up to i+1), we can compute multiple j's in parallel by using multiple accumulators.
    # We'll process 4 j's at a time in an inner loop over j, and inside that loop over k.
    # But the provided structure in the problem statement loops i, then j, then k.
    # To vectorize, we can swap loops: for i, for k, for j. But that's not standard.
    # Standard optimization for SYRK: block for cache, but here we do simple vectorization.

    # Given the constraints, let's vectorize the inner k loop for a single j.
    # But we can compute 4 consecutive j's simultaneously by loading 4 A[j][k] values using scalar loads? No.
    # We can use a technique: transpose A on the fly? Too complex.

    # Simpler: Use scalar for j loop, vector for k loop.
    # For each i, for each j from 0 to i:
    #   acc = 0
    #   for k=0 to m-1 step 4: load A[i][k..k+3], load A[j][k..k+3], mul, add to acc
    #   horizontal add acc
    #   C[i][j] = beta*C[i][j] + alpha*acc

    # This is straightforward and uses AVX2 for the k loop.
    # We'll implement that.

    # So we need to restructure: move j loop inside i loop, and vectorize k loop.
    # We already have i loop. Now inside, we do j loop.
    # Let's restart the inner loops.

    # We'll keep i in rdi.
    # For each i, we compute base_C_i = C + i*n
    # base_A_i = A + i*m

    # We'll use r14 = n, r15 = m, r12 = C, r13 = A.
    # Registers: 
    #   rdi = i
    #   rsi = j
    #   rbx = base_C_i (C + i*n)
    #   rbp = base_A_i (A + i*m)
    #   r8 = &A[j][0] = A + j*m
    #   r9 = loop counter for k
    #   xmm/ymm for vector ops.

    # Let's rewrite from .L_outer_i with this plan.

    jmp .L_outer_i_restart

.L_no_m:
    # m == 0, then sum_k is 0, so C[i][j] = beta * C[i][j] for j<=i
    # We still need to scale lower triangle by beta.
    xorq    %rdi, %rdi        # i=0
.L_scale_i:
    imulq   %r14, %rdi, %rax      # i*n
    leaq    (%r12,%rax,8), %rbp   # &C[i][0]
    movq    %rdi, %rcx            # j goes 0..i
    incq    %rcx
    xorq    %rsi, %rsi            # j=0
.L_scale_j:
    vmovsd  (%rbp,%rsi,8), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0   # beta * C[i][j]
    vmovsd  %xmm0, (%rbp,%rsi,8)
    incq    %rsi
    decq    %rcx
    jnz     .L_scale_j
    incq    %rdi
    cmpq    %r14, %rdi
    jne     .L_scale_i
    jmp     .L_done

.align 32
.L_outer_i_restart:
    # rdi = i
    imulq   %r14, %rdi, %rax      # i * n
    leaq    (%r12,%rax,8), %rbx   # rbx = &C[i][0]
    imulq   %r15, %rdi, %rax      # i * m
    leaq    (%r13,%rax,8), %rbp   # rbp = &A[i][0]

    xorq    %rsi, %rsi            # j = 0

.align 32
.L_inner_j:
    # Compute dot product of A[i] and A[j] for k=0..m-1
    # rsi = j
    imulq   %r15, %rsi, %rax      # j * m
    leaq    (%r13,%rax,8), %r8    # r8 = &A[j][0]

    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator for dot product (4 doubles)

    movq    %r15, %rcx
    andq    $~3, %rcx             # multiple of 4
    jz      .L_k_remainder
    xorq    %rax, %rax            # k = 0
.align 32
.L_k_loop_vec:
    vmovupd (%rbp,%rax,8), %ymm1      # A[i][k..k+3]
    vmovupd (%r8,%rax,8), %ymm2       # A[j][k..k+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rcx, %rax
    jne     .L_k_loop_vec

.L_k_remainder:
    # remainder k from rcx to m-1
    movq    %r15, %rdx
    subq    %rcx, %rdx              # remainder count
    jz      .L_hadd
    leaq    (%rbp,%rcx,8), %r9      # &A[i][rcx]
    leaq    (%r8,%rcx,8), %r10      # &A[j][rcx]
    xorq    %rax, %rax
.L_k_loop_scalar:
    vmovsd  (%r9,%rax,8), %xmm1
    vmovsd  (%r10,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # add to low lane of ymm0
    incq    %rax
    decq    %rdx
    jnz     .L_k_loop_scalar

.L_hadd:
    # Horizontal add of ymm0 (4 doubles)
    vhaddpd %ymm0, %ymm0, %ymm0     # adds pairs: [a0+a1, a2+a3, a0+a1, a2+a3]
    vperm2f128 $0x1, %ymm0, %ymm0, %ymm1  # swap 128-bit lanes
    vaddsd  %xmm1, %xmm0, %xmm0     # sum low 64 bits of both lanes
    # Now xmm0 has the dot product in low 64 bits.

    # Load C[i][j]
    vmovsd  (%rbx,%rsi,8), %xmm1
    vmulsd  %ymm5, %xmm1, %xmm1     # beta * C[i][j]
    vmulsd  %ymm4, %xmm0, %xmm0     # alpha * dot
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx,%rsi,8)

    incq    %rsi
    cmpq    %rdi, %rsi
    jle     .L_inner_j

    incq    %rdi
    cmpq    %r14, %rdi
    jne     .L_outer_i_restart

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size syrk, .-syrk
