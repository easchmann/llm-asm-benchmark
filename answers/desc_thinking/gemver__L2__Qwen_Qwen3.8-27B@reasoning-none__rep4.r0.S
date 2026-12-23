    .text
    .globl gemver
    .type gemver, @function

    # void gemver(long n, double alpha, double beta, double *A,
    #             const double *u1, const double *v1, const double *u2,
    #             const double *v2, double *w, double *x,
    #             const double *y, const double *z)
    #
    # System V calling convention:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8  = u2
    # r9  = v2
    # [rsp+8]  = w
    # [rsp+16] = x
    # [rsp+24] = y
    # [rsp+32] = z

    # We need to save the stack pointer and load w, x, y, z from stack.
    # We'll use a prologue to set up our own frame.

    # Registers we can use freely (callee-saved must be preserved):
    # Callee-saved: rbx, rbp, r12, r13, r14, r15
    # We'll save rbp, rbx, r12-r15 if we use them.

    # Let's plan the registers:
    # We need: n (count), A, u1, v1, u2, v2, w, x, y, z, alpha, beta
    # That's 12 values.

    # Strategy:
    # 1. Save callee-saved regs we need.
    # 2. Load w, x, y, z from stack.
    # 3. Step 1: A += u1 * v1^T + u2 * v2^T
    #    For each i in 0..n-1:
    #      For each j in 0..n-1:
    #        A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    #    We can do this as:
    #      For each i:
    #        load u1[i] into xmm, load u2[i] into xmm
    #        For each j:
    #          load v1[j], multiply with u1[i], add to A[i][j]
    #          load v2[j], multiply with u2[i], add to A[i][j]
    #
    #    Actually, we can combine: for each i, for each j:
    #      A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    #
    # 4. Step 2: x = x + beta * A^T * y + z
    #    For each i in 0..n-1:
    #      x[i] += beta * (sum_{j=0}^{n-1} A[j][i] * y[j]) + z[i]
    #    Note: A^T * y means (A^T y)[i] = sum_j A^T[i][j] y[j] = sum_j A[j][i] y[j]
    #    So for each i, we compute dot product of column i of A with y.
    #
    # 5. Step 3: w = w + alpha * A * x
    #    For each i in 0..n-1:
    #      w[i] += alpha * (sum_{j=0}^{n-1} A[i][j] * x[j])
    #    This is standard matrix-vector multiply.

    # Let's save registers:
    # We'll use:
    # rbx = n (we can use it as our loop counter storage, but we need rdi for n... actually we can move n to rbx)
    # Let me re-plan:

    # After loading from stack, we have:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8  = u2
    # r9  = v2
    # r10 = w (loaded from stack)
    # r11 = x (loaded from stack)
    # r12 = y (loaded from stack)  -- wait, r12 is callee-saved, must save
    # r13 = z (loaded from stack)  -- callee-saved

    # Let me use:
    # r12 = y, r13 = z (callee-saved, need to save/restore)
    # r14 = n (we can use another callee-saved for n)
    # r15 = temp

    # Actually, let me be more careful. Let me save rbp, rbx, r12, r13, r14, r15.

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsp, %rbp
    subq    $32, %rsp       # space for local vars if needed, or just alignment

    # Load w, x, y, z from stack
    movq    8(%rbp),  %r10     # w
    movq    16(%rbp), %r11     # x
    movq    24(%rbp), %r12     # y
    movq    32(%rbp), %r13     # z

    # Save n
    movq    %rdi, %r14         # n = r14

    # alpha in xmm0, beta in xmm1
    # A in rsi, u1 in rdx, v1 in rcx, u2 in r8, v2 in r9

    # =========================================
    # Step 1: A = A + u1 * v1^T + u2 * v2^T
    # =========================================
    # For i = 0 to n-1:
    #   u1_i = u1[i], u2_i = u2[i]
    #   For j = 0 to n-1:
    #     A[i*n+j] += u1_i * v1[j] + u2_i * v2[j]

    # We'll use a double loop.
    # Let's use:
    # rsi = A (but we need to modify it, so let's use a pointer to current row)
    # Actually, let me save A pointer in a callee-saved or just use it carefully.

    # Let me use:
    # rbx = row pointer for A (current row start)
    # And we'll iterate with i and j.

    # For step 1:
    movq    %rsi, %rbx         # rbx = A
    xorq    %rcx, %rcx         # i = 0 (use rcx as i counter, but rcx holds v1... let me rename)

    # Wait, rcx holds v1. Let me use different counters.
    # Let me use:
    # r15 = i counter
    # rcx = j counter (but rcx holds v1...)

    # Let me re-allocate. I'll save v1 and v2 in memory or use other regs.

    # Actually, let me just use the original registers and be careful:
    # rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # I'll use r15 as i, and a temp for j.

    # For i = 0 to n-1:
    xorl    %r15d, %r15d       # i = 0
.Lstep1_i:
    cmpq    %r15, %r14
    jge     .Lstep1_done

    # Load u1[i] and u2[i]
    movsd   (%rdx,%r15,8), %xmm2    # xmm2 = u1[i]
    movsd   (%r8,%r15,8),  %xmm3    # xmm3 = u2[i]

    # Now for j = 0 to n-1:
    #   A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # Row i starts at A + i*n, which is rsi + i*n*8 bytes
    # Let me compute row pointer:
    movq    %r14, %rax
    imulq   %r15, %rax
    leaq    (%rsi,%rax,8), %rax     # rax = A + i*n (element pointer)
    # Actually, we need byte offset: A + i*n*8
    # rax = i * n, then rax*8 + rsi
    # Let me redo:
    movq    %r14, %rax
    imulq   %r15, %rax              # rax = i * n
    leaq    (%rsi,%rax,8), %rax     # rax = A + i*n*8 = start of row i

    xorl    %ecx, %ecx              # j = 0 (using rcx as j counter, but rcx was v1! I need to save v1)
    # Wait, rcx holds v1 pointer. Let me save v1 in another reg.
    # Let me use r13? No, r13 is z.
    # Let me just save v1 on stack or use a different approach.

    # Actually, let me save v1 and v2 in r13 and r14? No, r14 is n.
    # Let me use the stack for v1 and v2 temporarily, or better, let me reload them when needed.

    # Alternative: I'll just re-read v1[j] from the original v1 pointer.
    # But I need the v1 pointer. Let me save it:
    movq    %rcx, %r13              # r13 = v1 (saving v1 pointer)
    movq    %r9,  %r15... 

    # Hmm, this is getting messy. Let me restart the register allocation more carefully.

    # New plan:
    # After prologue:
    # rbp = frame pointer
    # r14 = n
    # r12 = y
    # r13 = z
    # r10 = w
    # r11 = x
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8  = u2
    # r9  = v2
    # xmm0 = alpha
    # xmm1 = beta

    # For step 1, I'll save v1 (rcx) and v2 (r9) in r13 and... 
    # Actually r13 is z. Let me save z elsewhere or use stack.

    # Let me just use stack slots for temporary values.
    # Or better: let me use r15 as i counter, and use rcx for j counter, 
    # saving the v1 pointer before overwriting rcx.

    # For step 1:
    movq    %rcx, %r13              # r13 = v1 (save v1 pointer, overwriting z temporarily)
    # Wait, r13 is z. Let me save z to stack first.
    # Actually, I already loaded z into r13. Let me save it on stack.
    # This is getting complicated. Let me use a different strategy.

    # Let me just be explicit and use stack for temporaries.

    # Restart step 1:
    # I'll use r15 as i, and for the inner loop, I'll use rcx as j.
    # I need to save the v1 pointer. Let me save it in rbx (which I'm using for A row, 
    # but I can compute A row pointer on the fly).

    # Actually, let me just reload A row pointer each iteration.

    # Let me save v1 in r13 (temporarily overwriting z, saving z to stack):
    # Hmm, let me just use 8(%rbp) area for local temps.

    # I'll use:
    # -8(%rbp) = temp1
    # -16(%rbp) = temp2
    # -24(%rbp) = temp3

    # Actually, let me just carefully manage registers. Here's my final plan:

    # Step 1:
    # r15 = i
    # For each i:
    #   Save v1 pointer in rbx (we'll restore it)
    #   Use rcx as j counter
    #   After inner loop, restore v1 from rbx

    # But rbx is callee-saved and we're in the function, so that's fine.

    # Let me try this:

    # Actually, I realize I'm overcomplicating. Let me just write it out.

    # Let me start fresh with the step 1 code. I've already saved rbp, rbx, r12-r15.
    # Current state:
    # rbp = frame
    # r14 = n
    # r12 = y
    # r13 = z
    # r10 = w
    # r11 = x
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8  = u2
    # r9  = v2
    # xmm0 = alpha
    # xmm1 = beta

    # For step 1, I'll use:
    # r15 = i counter
    # rbx = j counter (callee-saved, but we're managing it)
    # I'll save v1 in r13 temporarily? No, r13 is z.
    
    # Let me save z on stack:
    # Actually, z is only needed in step 2, so I can reload it from the original stack location.
    # The original stack has z at 32(%rbp).
    
    # Let me just use:
    # r13 = v1 (for step 1), and reload z from stack when needed.

    # Step 1:
    movq    %rcx, %r13              # r13 = v1
    xorl    %r15d, %r15d            # i = 0
.Lstep1_i:
    cmpq    %r15, %r14
    jge     .Lstep1_done
    movsd   (%rdx,%r15,8), %xmm2    # xmm2 = u1[i]
    movsd   (%r8,%r15,8),  %xmm3    # xmm3 = u2[i]
    # Compute row pointer: A + i*n*8
    movq    %r14, %rax
    imulq   %r15, %rax
    leaq    (%rsi,%rax,8), %rax     # rax = pointer to A[i][0]
    xorl    %ebx, %ebx              # j = 0
.Lstep1_j:
    cmpq    %rbx, %r14
    jge     .Lstep1_next_i
    # A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    movsd   (%r13,%rbx,8), %xmm4    # xmm4 = v1[j]
    mulsd   %xmm2, %xmm4             # xmm4 = u1[i]*v1[j]
    movsd   (%r9,%rbx,8), %xmm5     # xmm5 = v2[j]
    mulsd   %xmm3, %xmm5             # xmm5 = u2[i]*v2[j]
    addsd   %xmm5, %xmm4             # xmm4 = u1[i]*v1[j] + u2[i]*v2[j]
    # Add to A[i][j]
    addsd   %xmm4, (%rax,%rbx,8)     # A[i*n+j] += xmm4
    incq    %rbx
    jmp     .Lstep1_j
.Lstep1_next_i:
    incq    %r15
    jmp     .Lstep1_i
.Lstep1_done:
    # Restore v1 to rcx
    movq    %r13, %rcx              # rcx = v1 (restore)

    # =========================================
    # Step 2: x = x + beta * A^T * y + z
    # =========================================
    # For i = 0 to n-1:
    #   x[i] += beta * (sum_{j=0}^{n-1} A[j][i] * y[j]) + z[i]
    # 
    # A is row-major, so A[j][i] = A[j*n + i]
    # For fixed i, we need to sum over j: A[j*n + i] * y[j]

    # We'll use:
    # r15 = i counter
    # For each i:
    #   accumulator = 0
    #   For j = 0 to n-1:
    #     accumulator += A[j*n + i] * y[j]
    #   x[i] += beta * accumulator + z[i]

    # y is in r12.
    # A is in rsi.
    # x is in r11.
    # z is in r13 (but wait, r13 was used for v1 in step 1, but we restored rcx to v1. r13 is still v1! I need to reload z.)
    
    # Let me reload z from stack:
    movq    32(%rbp), %r13          # r13 = z (reload)

    xorl    %r15d, %r15d            # i = 0
.Lstep2_i:
    cmpq    %r15, %r14
    jge     .Lstep2_done

    # Compute sum = sum_{j=0}^{n-1} A[j*n + i] * y[j]
    # For j = 0 to n-1:
    #   A[j*n + i] is at rsi + (j*n + i)*8
    #   y[j] is at r12 + j*8
    
    pxor    %xmm4, %xmm4             # accumulator = 0
    xorl    %ebx, %ebx               # j = 0
.Lstep2_j:
    cmpq    %rbx, %r14
    jge     .Lstep2_next_i

    # Compute index: j*n + i
    movq    %r14, %rax
    imulq   %rbx, %rax               # rax = j*n
    addq    %r15, %rax               # rax = j*n + i
    # Load A[j*n + i]
    movsd   (%rsi,%rax,8), %xmm5     # xmm5 = A[j*n + i]
    # Load y[j]
    movsd   (%r12,%rbx,8), %xmm6     # xmm6 = y[j]
    mulsd   %xmm6, %xmm5             # xmm5 = A[j*n+i] * y[j]
    addsd   %xmm5, %xmm4             # accumulator += xmm5
    incq    %rbx
    jmp     .Lstep2_j
.Lstep2_next_i:
    # x[i] += beta * accumulator + z[i]
    # xmm4 = accumulator, xmm1 = beta, r11 = x, r13 = z, r15 = i
    mulsd   %xmm1, %xmm4             # xmm4 = beta * accumulator
    movsd   (%r11,%r15,8), %xmm5     # xmm5 = x[i]
    addsd   %xmm4, %xmm5             # xmm5 = x[i] + beta*acc
    movsd   (%r13,%r15,8), %xmm6     # xmm6 = z[i]
    addsd   %xmm6, %xmm5             # xmm5 = x[i] + beta*acc + z[i]
    movsd   %xmm5, (%r11,%r15,8)     # x[i] = xmm5
    incq    %r15
    jmp     .Lstep2_i
.Lstep2_done:

    # =========================================
    # Step 3: w = w + alpha * A * x
    # =========================================
    # For i = 0 to n-1:
    #   w[i] += alpha * (sum_{j=0}^{n-1} A[i][j] * x[j])
    # 
    # A is row-major, so A[i][j] = A[i*n + j]
    # For fixed i, we sum over j: A[i*n + j] * x[j]

    # w is in r10.
    # A is in rsi.
    # x is in r11.
    # alpha is in xmm0.

    xorl    %r15d, %r15d            # i = 0
.Lstep3_i:
    cmpq    %r15, %r14
    jge     .Lstep3_done

    # Compute sum = sum_{j=0}^{n-1} A[i*n + j] * x[j]
    # Row i starts at rsi + i*n*8
    movq    %r14, %rax
    imulq   %r15, %rax
    leaq    (%rsi,%rax,8), %rax     # rax = pointer to A[i][0]
    
    pxor    %xmm4, %xmm4             # accumulator = 0
    xorl    %ebx, %ebx               # j = 0
.Lstep3_j:
    cmpq    %rbx, %r14
    jge     .Lstep3_next_i

    # A[i][j] = *(rax + j*8)
    movsd   (%rax,%rbx,8), %xmm5     # xmm5 = A[i][j]
    movsd   (%r11,%rbx,8), %xmm6     # xmm6 = x[j]
    mulsd   %xmm6, %xmm5             # xmm5 = A[i][j] * x[j]
    addsd   %xmm5, %xmm4             # accumulator += xmm5
    incq    %rbx
    jmp     .Lstep3_j
.Lstep3_next_i:
    # w[i] += alpha * accumulator
    mulsd   %xmm0, %xmm4             # xmm4 = alpha * accumulator
    movsd   (%r10,%r15,8), %xmm5     # xmm5 = w[i]
    addsd   %xmm4, %xmm5             # xmm5 = w[i] + alpha*acc
    movsd   %xmm5, (%r10,%r15,8)     # w[i] = xmm5
    incq    %r15
    jmp     .Lstep3_i
.Lstep3_done:

    # Epilogue
    leaveq
    retq

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
