    .text
    .globl syrk
    .type syrk, @function

syrk:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load A pointer from stack
    movq    40(%rsp), %rcx      # RCX = A

    # Set up register aliases
    movq    %rdi, %r12          # R12 = i (outer loop counter)
    movq    %rsi, %r13          # R13 = m
    movq    %r8, %r14           # R14 = C base pointer
    movq    %rdi, %r15          # R15 = n

    # Load alpha and beta into XMM registers
    movsd   (%rdx), %xmm0       # XMM0 = alpha
    movsd   (%r9), %xmm1        # XMM1 = beta

    xorl    %r12d, %r12d        # i = 0

.Louter_loop:
    cmpq    %r15, %r12
    jge     .Ldone

    # Calculate pointers for row i
    # RBX = C + i*n
    movq    %r14, %rbx
    imulq   %r15, %rbx          # rbx = i * n
    leaq    (%r14, %rbx, 8), %rbx  # rbx = C + i*n*8

    # RSI = A + i*m
    movq    %rcx, %rsi
    imulq   %r13, %rsi          # rsi = i * m
    leaq    (%rcx, %rsi, 8), %rsi  # rsi = A + i*m*8

    # --- Scale C[i][0..i] by beta ---
    # Number of elements to scale: i + 1
    movq    %r12, %r16
    incq    %r16                # r16 = i + 1

    # Save the count to handle remainder
    movq    %r16, %r17          # r17 = original count

    # Check if count is odd; if so, handle one scalar element
    andq    $1, %r17
    jz      .Lscale_even

    # Handle one scalar element (the first one, at RBX)
    movsd   (%rbx), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%rbx)
    addq    $8, %rbx
    decq    %r16                # remaining count decremented by 1

.Lscale_even:
    # Now r16 is even (or zero). Process in pairs.
    # Number of vector iterations = r16 / 2
    shrq    $1, %r16            # r16 = (i+1 - odd_adjustment) / 2

.Lscale_vec_loop:
    testq   %r16, %r16
    jz      .Lj_loop_start

    # Load 2 doubles, multiply by beta, store
    movupd  (%rbx), %xmm2
    mulpd   %xmm1, %xmm2
    movupd  %xmm2, (%rbx)

    addq    $16, %rbx
    decq    %r16
    jmp     .Lscale_vec_loop

.Lj_loop_start:
    # RSI points to A[i][0..m-1]
    # RBX points to C[i][0..n-1], but we only care about C[i][0..i]
    # We'll use a separate pointer for C row, let's call it RDX
    movq    %rbx, %rdx          # RDX = pointer to C[i][0]

    # j loop: j from 0 to i
    xorl    %r13d, %r13d        # j = 0 (reusing R13, but we need m. Let's save m elsewhere)
    # Oops, R13 holds m. Let's use R16 for j? No, R16 was used for scaling.
    # Let's re-allocate: Use R16 for j.
    # But R13 is m. Let's move m to R16? No, R16 is free now.
    movq    %rsi, %r16          # R16 = ptr_A_i (save for k-loop reset)

.Lj_loop:
    cmpq    %r12, %r13
    jg      .Lnext_i

    # For current j, compute dot product of A[i][*] and A[j][*]
    # RSI = A + i*m (row i)
    # RDX_temp = A + j*m (row j)

    movq    %rcx, %r17          # R17 = A base
    imulq   %r13, %r17          # r17 = j * m
    leaq    (%rcx, %r17, 8), %r17  # r17 = A + j*m*8

    # Initialize accumulators
    xorps   %xmm2, %xmm2        # acc_low = 0
    xorps   %xmm3, %xmm3        # acc_high = 0

    movq    %r13, %r16          # save j for pointer reset? No, RSI is fixed for row i.
    movq    %rsi, %r16          # R16 = ptr_A_i (current position in row i)
    movq    %r17, %rdx          # RDX = ptr_A_j (current position in row j)

    # k-loop: process 2 doubles at a time
    movq    %r13, %r16          # wait, R13 is m. Let's use R16 for count = m
    # Actually, m is in R13. Let's use R16 for k-count.
    movq    %r13, %r16          # r16 = m

.Lk_loop:
    cmpq    $2, %r16
    jl      .Lk_tail

    # Load 2 doubles from row i
    movupd  (%r16), %xmm4       # WRONG: R16 is count. Need separate pointer.
    # Let's fix pointers. Use RBX for A_i ptr, RDX for A_j ptr.
    # But RBX was C row. Let's use R15 for A_i ptr? No, R15 is n.
    # Let's re-allocate inside j-loop:
    # R15 is n, can't use.
    # Let's use RBP? Not saved. Let's push/pop RBP.
    # Or use stack? Too slow.
    # Let's swap: Use RBX for A_i, RDX for A_j, and R12/R13 for i/j?
    # Current: R12=i, R13=m, R14=C, R15=n, RBX=C_row, RSI=A_row_i.
    # We need two pointers for k-loop: one for A[i][k], one for A[j][k].
    # Let's use RBX for A[i][k] and RDX for A[j][k].
    # But RBX currently points to C[i][0]. We can save C row pointer in R15? No.
    # Let's save C row pointer in R15? No, R15 is n.
    # Let's use RBP. Add push/pop for RBP.

    # This is getting messy. Let's restart with a cleaner register plan.
    # But for now, let's assume we can use RBP by pushing it.
    # Since I already pushed RBX,R12-R15, let's add RBP.

    # I will rewrite the function with proper register allocation.

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk
