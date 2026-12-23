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

    .Lfunc_start:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save w, x, y, z to stack (they are at [rsp+8], [rsp+16], [rsp+24], [rsp+32] before pushes)
    # After 6 pushes, rsp is 48 bytes lower.
    # Original args: [rsp_orig+8]=w, [rsp_orig+16]=x, [rsp_orig+24]=y, [rsp_orig+32]=z
    # rsp_orig = rsp + 48
    # So w is at [rsp+56], x at [rsp+64], y at [rsp+72], z at [rsp+80]

    # Let's save them to local slots for easy access
    subq    $32, %rsp

    # Save arguments we need to keep
    movq    %rdi, -8(%rbp)      # n
    movq    %rsi, -16(%rbp)     # A
    movq    %rdx, -24(%rbp)     # u1
    movq    %rcx, -32(%rbp)     # v1
    movq    %r8,  -40(%rbp)     # u2
    movq    %r9,  -48(%rbp)     # v2

    # Load w, x, y, z from the original stack frame
    # Original rsp is now rbp+8 (since we pushed rbp first)
    # Actually, after pushq %rbp, rsp points to saved rbp.
    # The arguments are at [rsp_original + 8], etc.
    # rsp_original = rbp + 8
    # So w = [rbp+16], x = [rbp+24], y = [rbp+32], z = [rbp+40]
    # Wait, let me reconsider.
    # Before function: rsp points to return address.
    # [rsp] = return address
    # [rsp+8] = w
    # [rsp+16] = x
    # [rsp+24] = y
    # [rsp+32] = z
    # After pushq %rbp: rsp = old_rsp - 8, [rbp] = old_rbp, rbp = old_rsp
    # So [rbp] = return address, [rbp+8] = w, [rbp+16] = x, [rbp+24] = y, [rbp+32] = z

    movq    8(%rbp),  %r10      # r10 = w
    movq    16(%rbp), %r11      # r11 = x
    movq    24(%rbp), %r12      # r12 = y
    movq    32(%rbp), %r13      # r13 = z

    # Now set up registers:
    movq    -8(%rbp),  %r14     # r14 = n
    movq    -16(%rbp), %rsi     # rsi = A
    movq    -24(%rbp), %rdx     # rdx = u1
    movq    -32(%rbp), %rcx     # rcx = v1
    movq    -40(%rbp), %r8      # r8 = u2
    movq    -48(%rbp), %r9      # r9 = v2

    # xmm0 = alpha, xmm1 = beta (already in registers from call)

    # =========================================
    # Step 1: A = A + u1 * v1^T + u2 * v2^T
    # =========================================
    # For i = 0 to n-1:
    #   u1_i = u1[i], u2_i = u2[i]
    #   For j = 0 to n-1:
    #     A[i*n+j] += u1_i*v1[j] + u2_i*v2[j]

    xorl    %r15d, %r15d        # i = 0
.Lstep1_i:
    cmpq    %r15, %r14
    jge     .Lstep1_done

    # Load u1[i] and u2[i]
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
    movsd   (%rcx,%rbx,8), %xmm4    # xmm4 = v1[j]
    mulsd   %xmm2, %xmm4             # xmm4 = u1[i]*v1[j]
    movsd   (%r9,%rbx,8), %xmm5     # xmm5 = v2[j]
    mulsd   %xmm3, %xmm5             # xmm5 = u2[i]*v2[j]
    addsd   %xmm5, %xmm4             # xmm4 = u1[i]*v1[j] + u2[i]*v2[j]
    addsd   %xmm4, (%rax,%rbx,8)     # A[i*n+j] += xmm4
    incq    %rbx
    jmp     .Lstep1_j
.Lstep1_next_i:
    incq    %r15
    jmp     .Lstep1_i
.Lstep1_done:

    # =========================================
    # Step 2: x = x + beta * A^T * y + z
    # =========================================
    # For i = 0 to n-1:
    #   x[i] += beta * (sum_{j=0}^{n-1} A[j][i] * y[j]) + z[i]

    xorl    %r15d, %r15d            # i = 0
.Lstep2_i:
    cmpq    %r15, %r14
    jge     .Lstep2_done

    # Compute sum = sum_{j=0}^{n-1} A[j*n + i] * y[j]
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

    xorl    %r15d, %r15d            # i = 0
.Lstep3_i:
    cmpq    %r15, %r14
    jge     .Lstep3_done

    # Compute sum = sum_{j=0}^{n-1} A[i*n + j] * x[j]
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
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    retq

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
