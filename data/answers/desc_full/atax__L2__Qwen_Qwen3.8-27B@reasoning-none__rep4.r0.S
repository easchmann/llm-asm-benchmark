    .globl atax
    .type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V calling convention:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = x
#   r8  = y
#   r9  = tmp
#
# Computes: y = A^T * (A * x)
#   tmp = A * x       (length m)
#   y   = A^T * tmp   (length n)

atax:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8

    # Assign to convenient registers
    movq    %rdi, %r12      # r12 = m
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = x
    movq    %r8,  %r10      # r10 = y
    movq    %r9,  %r11      # r11 = tmp

    # ---- Step 1: tmp = A * x ----
    # for i in 0..m-1:
    #   tmp[i] = sum_{j=0..n-1} A[i*n + j] * x[j]

    movq    %r12, %rax      # outer loop counter i = m (we'll decrement)
    jz      .skip_tmp       # if m == 0 (shouldn't happen but be safe)
    # We'll do a loop over i (rows of A)
    # i goes from 0 to m-1, we use rax as remaining count
    leaq    0(%r14), %rbx   # rbx = A + i*n (will update each iteration)
    # Actually let's use a different approach: iterate i from 0 to m-1
    movq    $0, %rax        # i = 0
    .tmp_loop:
        cmpq    %r12, %rax
        jge     .tmp_done
        # Compute dot product of row i of A with x
        movq    %r13, %rcx  # j remaining = n
        xorpd   %xmm0, %xmm0  # accumulator for dot product (lo)
        xorpd   %xmm1, %xmm1  # we can use scalar or 128-bit; let's use scalar for simplicity
        # Actually let's just do scalar FP multiply-add
        leaq    (%r14,%rax,8), %rsi  # this is wrong, A is double*, A + i*n*8
        # A[i*n + j] is at A + (i*n + j)*8 bytes
        movq    %r13, %rdx  # d = n (for inner loop, we'll use rdx as j remaining)
        leaq    (%r14,%rax,8), %rsi
        # Wait, A is double*, so byte offset is (i*n+j)*8
        # Let me recompute: base of row i is A + i*n, in bytes that's A + i*n*8
        # Since i is in rax and n is in r13, byte offset = i*n*8
        # Use: lea (rax, r13, 8) doesn't work directly. Let's compute differently.
        # Actually: offset = i * n * 8. We can compute i*n first then scale.
        # Let's just use: movq r13, rdx; imulq rax, rdx  # rdx = i*n
        # Then row start = A + rdx*8
        movq    %r13, %rdx
        imulq   %rax, %rdx          # rdx = i * n
        leaq    (%r14,%rdx,8), %rsi # rsi = &A[i*n] (start of row i)

        # Inner loop: j from 0 to n-1
        movq    %r13, %rcx          # rcx = n (count for inner loop)
        xorpd   %xmm0, %xmm0        # accumulator
        .inner_tmp:
            cmpl    $0, %rcx
            jle     .inner_tmp_done
            decq    %rcx
            # Load A[i*n + j] and x[j]
            # j = n - rcx - 1... let's use rcx as j index from 0
            # Actually let's redo: use rcx as j going from 0 to n-1
            # Let me restructure: use rcx = j
            # Start over the inner loop with j = 0
            # I'll use a cleaner approach

        # Let me restart the inner loop properly
        .inner_tmp:
            # rcx will be j, starting from 0
            # We need j < n
            # Let me use: movq $0, %rcx as j, and compare with n
            # But we already have rcx modified. Let me use a different counter.
            # Let me use rbp... no, it's saved. Use a local variable approach.
            # Actually let me just use the pattern: j=0; while(j<n) {...; j++}
            # Use rcx as j, we set it before the loop

            # This is getting messy. Let me rewrite the inner part cleanly.
            # I'll use: movq $0, %r8 as j? No, r8 is y.
            # Let me use a different set. I'll use %rcx for j counter.

            # Reload rcx for inner loop
            # Actually, let me just restart the inner loop section cleanly:

            # For row i, compute dot(A + i*n, x, n)
            # j from 0 to n-1
            movq    $0, %rcx          # j = 0
            xorpd   %xmm0, %xmm0      # acc = 0
            .inner_loop:
                cmpq    %r13, %rcx
                jge     .inner_done
                # acc += A[i*n + rcx] * x[rcx]
                movsd   (%r14,%rdx,8), %xmm1   # xmm1 = A[i*n + j]
                movsd   (%r15,%rcx,8), %xmm2   # xmm2 = x[j]
                mulsd   %xmm2, %xmm1
                addsd   %xmm1, %xmm0
                incq    %rcx
                jmp     .inner_loop
            .inner_done:
            # Store tmp[i] = xmm0
            movsd   %xmm0, (%r11,%rax,8)
            # i++
            incq    %rax
            jmp     .tmp_loop
    .tmp_done:
    .skip_tmp:

    # ---- Step 2: y = A^T * tmp ----
    # for j in 0..n-1:
    #   y[j] = sum_{i=0..m-1} A[i*n + j] * tmp[i]

    movq    $0, %rax          # j = 0
    .y_loop:
        cmpq    %r13, %rax
        jge     .y_done
        # y[j] = sum_{i=0..m-1} A[i*n + j] * tmp[i]
        movq    $0, %rcx      # i = 0
        xorpd   %xmm0, %xmm0  # acc = 0
        .inner_y:
            cmpq    %r12, %rcx
            jge     .inner_y_done
            # A[rcx*n + rax] is at A + (rcx*n + rax)*8
            movq    %r13, %rdx
            imulq   %rcx, %rdx        # rdx = rcx * n
            # offset = (rcx*n + rax) * 8
            addq    %rax, %rdx        # rdx = rcx*n + rax
            movsd   (%r14,%rdx,8), %xmm1   # xmm1 = A[i*n + j]
            movsd   (%r11,%rcx,8), %xmm2   # xmm2 = tmp[i]
            mulsd   %xmm2, %xmm1
            addsd   %xmm1, %xmm0
            incq    %rcx
            jmp     .inner_y
        .inner_y_done:
        movsd   %xmm0, (%r10,%rax,8)
        incq    %rax
        jmp     .y_loop
    .y_done:

    popq    %r9
    popq    %r8
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size atax, .-atax
