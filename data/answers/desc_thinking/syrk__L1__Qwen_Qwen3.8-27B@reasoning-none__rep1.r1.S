    .text
    .globl syrk
    .type syrk, @function

syrk:
    # System V calling convention:
    # rdi = n
    # rsi = m
    # rdx = alpha (passed in xmm0, but we need to be careful)
    # Actually, for floating point arguments, they are passed in XMM registers:
    # xmm0 = alpha
    # xmm1 = beta
    # rdi = n
    # rsi = m
    # rdx = C
    # rcx = A
    # Wait, let me check: for function syrk(long n, long m, double alpha, double beta, double *C, const double *A)
    # The first 6 integer/pointer args go in: rdi, rsi, rdx, rcx, r8, r9
    # But floating point args go in xmm0, xmm1, ...
    # So: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
    # Wait, that's only if we follow the order. Let me think again.
    # The declaration is: void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
    # Integer args: n, m, C, A → rdi, rsi, rdx, rcx
    # Float args: alpha, beta → xmm0, xmm1
    # But wait, the order matters. The first argument is n (int), second m (int), third alpha (double), fourth beta (double), fifth C (ptr), sixth A (ptr).
    # In System V, integer args use rdi, rsi, rdx, rcx, r8, r9 and float args use xmm0-xmm7 independently.
    # So: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A? No, that's not right either.
    # Actually, all arguments are passed in the order they appear, but integer/pointer args go to the integer registers and float args go to xmm registers, but they are interleaved by position.
    # Let me reconsider: the first two args (n, m) are integers → rdi, rsi
    # The next two args (alpha, beta) are doubles → xmm0, xmm1
    # The next two args (C, A) are pointers → rdx, rcx? Or r8, r9?
    # Actually, I think the mapping is:
    # Position 0: n → rdi
    # Position 1: m → rsi
    # Position 2: alpha → xmm0
    # Position 3: beta → xmm1
    # Position 4: C → rdx
    # Position 5: A → rcx
    # Yes, that seems right.

    # Save callee-saved registers
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    pushq   %r9

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = m
    vmovsd  %xmm0, %xmm6    # xmm6 = alpha
    vmovsd  %xmm1, %xmm7    # xmm7 = beta
    movq    %rdx, %r14      # r14 = C
    movq    %rcx, %r15      # r15 = A

    # If n == 0, nothing to do
    cmpq    $0, %r12
    jle     .L_done

    # Main loop over i
    xorl    %ecx, %ecx        # ecx = i

.L_i_loop:
    # i = ecx
    # Compute pointer to A[i]
    movq    %r13, %rax
    imulq   %rcx, %rax
    shlq    $3, %rax
    addq    %r15, %rax        # rax = &A[i][0]

    # Compute pointer to C[i][0]
    movq    %r12, %rbx
    imulq   %rcx, %rbx
    shlq    $3, %rbx
    addq    %r14, %rbx        # rbx = &C[i][0]

    # Now loop over j = 0 to i
    xorl    %edx, %edx        # edx = j

.L_j_loop:
    # j = edx
    # Compute pointer to A[j]
    movq    %r13, %r11
    imulq   %rdx, %r11
    shlq    $3, %r11
    addq    %r15, %r11        # r11 = &A[j][0]

    # Compute dot product of A[i] (at rax) and A[j] (at r11) of length m (r13)
    # Result in xmm0

    # Let's use AVX: process 4 doubles at a time
    # Initialize accumulator
    vpxor   %ymm2, %ymm2, %ymm2   # ymm2 = 0

    # Pointer to A[i] current = rax, A[j] current = r11
    # Count = m = r13

    movq    %r13, %r10          # r10 = remaining elements
    movq    %r10, %r9
    shrq    $2, %r9             # r9 = m / 4

    # Process full 4-element groups
    testq   %r9, %r9
    je      .L_dot_rem          # jump to remainder if no full groups

.L_dot_loop:
    vmovupd (%rax), %ymm0       # load 4 doubles from A[i]
    vmovupd (%r11), %ymm1       # load 4 doubles from A[j]
    vmulpd  %ymm1, %ymm0, %ymm0 # ymm0 = element-wise product
    vaddpd  %ymm0, %ymm2, %ymm2 # accumulate
    addq    $32, %rax
    addq    $32, %r11
    decq    %r9
    jnz     .L_dot_loop

.L_dot_rem:
    # Handle remaining elements: m % 4 elements
    movq    %r10, %r9
    andq    $3, %r9             # r9 = m % 4

    testq   %r9, %r9
    je      .L_dot_done

.L_dot_rem_loop:
    # Load one double from A[i] and A[j], multiply, add to ymm2
    movsd   (%rax), %xmm0
    movsd   (%r11), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm2        # add to low double of ymm2
    addq    $8, %rax
    addq    $8, %r11
    decq    %r9
    jnz     .L_dot_rem_loop

.L_dot_done:
    # Reduce ymm2 (4 doubles) to a single double
    vextractf128 $1, %ymm2, %xmm0    # xmm0 = [a2, a3]
    vextractf128 $0, %ymm2, %xmm1    # xmm1 = [a0, a1]
    vaddpd  %xmm0, %xmm1, %xmm1      # xmm1 = [a0+a2, a1+a3]
    # Now sum the two elements in xmm1
    # Use haddps or addpd with shuffle
    # Let's use a different approach:
    # Sum xmm1[0] + xmm1[1]
    # We can use:
    #   vmovhlps xmm1, xmm0 → xmm0 = [a1+a3, a1+a3] (wait, no)
    # Actually, let's use:
    #   vshufpd $0x1, xmm1, xmm1, xmm0  # swap: xmm0 = [a1+a3, a0+a2]
    #   vaddpd xmm1, xmm0, xmm0         # xmm0 = [a0+a2+a1+a3, a0+a2+a1+a3]
    # But let's use a simpler method:
    #   vshufpd $0x1, %xmm1, %xmm1, %xmm0  # xmm0 = [a1+a3, a0+a2]
    #   vaddpd %xmm1, %xmm0, %xmm0         # xmm0 = [a0+a2+a1+a3, a0+a2+a1+a3]
    vshufpd $0x1, %xmm1, %xmm1, %xmm0
    vaddpd  %xmm1, %xmm0, %xmm0
    # Now xmm0[0] has the sum

    # C[i][j] = beta * C[i][j] + alpha * dot
    # C[i][j] is at rbx + j*8
    movq    %rdx, %r11
    shlq    $3, %r11
    addq    %rbx, %r11               # r11 = &C[i][j]

    movsd   (%r11), %xmm1            # load C[i][j]
    mulsd   %xmm7, %xmm1             # xmm1 = beta * C[i][j]
    mulsd   %xmm6, %xmm0             # xmm0 = alpha * dot
    addsd   %xmm1, %xmm0             # xmm0 = result
    movsd   %xmm0, (%r11)            # store back

    # Next j
    incq    %rdx
    cmpq    %rcx, %rdx
    jle     .L_j_loop

    # Next i
    incq    %rcx
    cmpq    %r12, %rcx
    jl      .L_i_loop

.L_done:
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size syrk, .-syrk
