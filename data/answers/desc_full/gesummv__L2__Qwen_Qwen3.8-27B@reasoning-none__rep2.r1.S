    .globl gesummv
    .type gesummv, @function

gesummv:
    # void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
    #
    # System V ABI (x86-64 Linux):
    #   rdi = n
    #   xmm0 = alpha
    #   xmm1 = beta
    #   rdx = A
    #   r8  = B
    #   r9  = tmp
    #   stack: [rsp+8] = x (7th arg), [rsp+16] = y (8th arg)
    #
    # We preserve callee-saved registers.

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9

    # Now save alpha and beta to stack so we can preserve xmm registers properly
    # Actually, let's just work carefully. Let me restructure.

    # Stack layout:
    # [rbp+0]   = saved rbp
    # [rbp-8]   = saved rbx
    # [rbp-16]  = saved r12
    # [rbp-24]  = saved r13
    # [rbp-32]  = saved r14
    # [rbp-40]  = saved r15
    # [rbp-48]  = saved r11
    # [rbp-56]  = saved r10
    # [rbp-64]  = saved r9
    # Below that are the stack args: x at [rbp-72], y at [rbp-80]

    movq    -72(%rbp), %r12    # x pointer
    movq    -80(%rbp), %r13    # y pointer
    movq    %rdi, %r14         # n
    movq    %rdx, %r15         # A pointer
    movq    %r8, %rbx          # B pointer
    # r9 was saved, but we need tmp pointer. Let's get it from r9 before we overwrote.
    # Actually r9 is still in register, we just pushed it. Let me fix this.

    # Let me redo the approach more carefully.

    # I'll restructure: save all necessary regs, then work with them.

    # The issue: r9 holds tmp. After pushq %r9, r9 is on stack but still in register.
    # Let me just use r9 directly since we haven't clobbered it yet.

    # Actually, let me just be more careful and use a clean approach.

    # Reload: let me just restart the logic properly.

    # n = r14, A = r15, B = rbx, tmp = r9, x = r12, y = r13
    # alpha in xmm0, beta in xmm1

    # Check if n == 0 (though problem says n >= 1, let's be safe)
    testq   %r14, %r14
    je      .Lend

    # ============================================================
    # Phase 1: tmp = A * x
    # For each row i (0 to n-1):
    #   tmp[i] = sum over j of A[i][j] * x[j]
    # ============================================================

    # Use r10 as loop counter for outer loop
    # Use r11 as loop counter for inner dot product

    # rsi will hold pointer to current row in A
    # rdi will hold pointer to x

.Louter1:
    movq    %r14, %r10          # r10 = n (will decrement as outer loop counter)
    leaq    (%r15), %rsi        # rsi = A (start of matrix)
    movq    %r14, %r11          # r11 = n (for inner loop, we'll use separate)

    # Actually, let me use a cleaner approach with explicit indices.

.Louter_loop1:
    # r10 = current row index (starts at 0, goes to n-1)
    # We'll set up before entering the loop

    # Let me restart the loop structure

    movq    $0, %r10            # row index i = 0

.Lrow1:
    cmpq    %r14, %r10
    je      .Lrow1_done

    # Compute pointer to A[i][0] = A + i*n*8
    movq    %r14, %rax
    imulq   %r10, %rax
    shlq    $3, %rax
    leaq    (%r15, %rax), %rsi  # rsi = &A[i*n]

    # Compute dot product: sum over j=0..n-1 of A[i*n+j] * x[j]
    movq    $0, %r11            # j = 0
    xorpd   %xmm2, %xmm2        # accumulator = 0

.Ldot1:
    cmpq    %r14, %r11
    je      .Ldot1_done

    movsd   (%rsi, %r11, 8), %xmm3   # A[i][j]
    movsd   (%r12, %r11, 8), %xmm4   # x[j]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %r11
    jmp     .Ldot1

.Ldot1_done:
    # Store tmp[i] = accumulator
    movsd   %xmm2, (%r9, %r10, 8)

    incq    %r10
    jmp     .Lrow1

.Lrow1_done:
    # ============================================================
    # Phase 2: y = alpha * tmp
    # For i = 0 to n-1: y[i] = alpha * tmp[i]
    # ============================================================

    movq    $0, %r10

.Lrow2:
    cmpq    %r14, %r10
    je      .Lrow2_done

    movsd   (%r9, %r10, 8), %xmm3    # tmp[i]
    mulsd   %xmm0, %xmm3              # alpha * tmp[i]
    movsd   %xmm3, (%r13, %r10, 8)   # y[i]

    incq    %r10
    jmp     .Lrow2

.Lrow2_done:
    # ============================================================
    # Phase 3: y += beta * B * x
    # For each row i: y[i] += beta * (B row i dot x)
    # ============================================================

    movq    $0, %r10

.Lrow3:
    cmpq    %r14, %r10
    je      .Lrow3_done

    # Pointer to B[i][0]
    movq    %r14, %rax
    imulq   %r10, %rax
    shlq    $3, %rax
    leaq    (%rbx, %rax), %rsi        # rsi = &B[i*n]

    # Dot product of B row i and x
    movq    $0, %r11
    xorpd   %xmm2, %xmm2

.Ldot3:
    cmpq    %r14, %r11
    je      .Ldot3_done

    movsd   (%rsi, %r11, 8), %xmm3    # B[i][j]
    movsd   (%r12, %r11, 8), %xmm4    # x[j]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %r11
    jmp     .Ldot3

.Ldot3_done:
    # y[i] += beta * (B row i dot x)
    mulsd   %xmm1, %xmm2              # beta * dot
    movsd   (%r13, %r10, 8), %xmm3   # y[i]
    addsd   %xmm2, %xmm3              # y[i] + beta*dot
    movsd   %xmm3, (%r13, %r10, 8)

    incq    %r10
    jmp     .Lrow3

.Lrow3_done:
    jmp     .Lend

.Lend:
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
