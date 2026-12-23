	.text
	.globl gemver
	.type gemver, @function

# void gemver(long n, double alpha, double beta,
#             double *A, const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Register assignments at entry (System V ABI):
#   %rdi = n
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rsi = A
#   %rdx = u1
#   %rcx = v1
#   %r8  = u2
#   %r9  = v2
#   [%rsp+8]  = w
#   [%rsp+16] = x
#   [%rsp+24] = y
#   [%rsp+32] = z

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %rbx

    # Save alpha and beta
    # %xmm4 = alpha
    movsd   %xmm0, %xmm4
    # %xmm5 = beta
    movsd   %xmm1, %xmm5

    # %r10 = n
    movq    %rdi, %r10

    # %r11 = w (from stack)
    # The stack frame is: [rbp][rbx][r10][r11][r12][r13][r14][r15][rbp]
    # After push %rbp and mov %rsp,%rbp, the old stack is at 8(%rbp)
    # Then we push r15, r14, r13, r12, r11, r10, rbx
    # So the original args are at:
    #   8(%rbp) + 7*8 = 8(%rbp) for the first arg after rbp
    # Actually, let's recalculate:
    # Initial stack on entry:
    #   rsp -> arg6 (z) at rsp+32? No.
    # The System V ABI puts args in:
    #   rdi, rsi, rdx, rcx, r8, r9, then stack.
    # So stack has: w, x, y, z in order (right to left in memory? No, left to right).
    # Actually, the calling convention pushes arguments in order, so:
    #   [rsp]     = first stack arg = w
    #   [rsp+8]   = second stack arg = x
    #   [rsp+16]  = third stack arg = y
    #   [rsp+24]  = fourth stack arg = z
    #
    # After we do:
    #   pushq %rbp  -> rsp -= 8, [rsp] = old rbp
    #   movq %rsp, %rbp -> rbp = rsp
    #   pushq %r15  -> rsp -= 8
    #   pushq %r14
    #   pushq %r13
    #   pushq %r12
    #   pushq %r11
    #   pushq %r10
    #   pushq %rbx
    #
    # So now rsp = rbp - 7*8 = rbp - 56
    # The original stack args are now at:
    #   w at rbp + 8 (because rbp points to old rbp, and old rsp was rbp, and w was at old rsp)
    #   Wait: old rsp pointed to w. We pushed rbp onto the stack, so old rsp is now at [rbp].
    #   No: push %rbp stores old rbp at [rsp] and decrements rsp. Then we set rbp = rsp.
    #   So old rbp is at [rbp], and old rsp is at [rbp+8]? No.
    #   Let's trace:
    #   Entry: rsp -> w, rsp+8 -> x, rsp+16 -> y, rsp+24 -> z
    #   push %rbp: rsp -> old_rbp, old rsp is now at rsp+8
    #   mov %rsp, %rbp: rbp -> old_rbp
    #   So old rsp (which pointed to w) is at rbp+8.
    #   Therefore:
    #   w is at [rbp+8]
    #   x is at [rbp+16]
    #   y is at [rbp+24]
    #   z is at [rbp+32]
    #
    # After the 7 more pushes, rsp has moved down, but rbp is still pointing to old_rbp.
    # So the args are still at rbp+8, rbp+16, rbp+24, rbp+32.

    # %r11 = w
    movq    8(%rbp), %r11
    # %r12 = x
    movq    16(%rbp), %r12
    # %r13 = y
    movq    24(%rbp), %r13
    # %rbx = z
    movq    32(%rbp), %rbx

    # Check n
    cmpq    $0, %r10
    jle     .Ldone

    # ================================================================
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ================================================================
    movq    $0, %rax

.Lphase1_i:
    cmpq    %r10, %rax
    jge     .Lphase1_done

    # Load u1[i] and u2[i]
    leaq    (%rdx, %rax, 8), %r14
    movsd   (%r14), %xmm6          # xmm6 = u1[i]

    leaq    (%r8,  %rax, 8), %r14
    movsd   (%r14), %xmm7          # xmm7 = u2[i]

    # j from 0 to n-1
    movq    $0, %r15

.Lphase1_j:
    cmpq    %r10, %r15
    jge     .Lphase1_j_done

    # Compute A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    # v1[j]
    leaq    (%rcx, %r15, 8), %r14
    movsd   (%r14), %xmm8          # xmm8 = v1[j]
    mulsd   %xmm6, %xmm8           # xmm8 = u1[i] * v1[j]

    # v2[j]
    leaq    (%r9,  %r15, 8), %r14
    movsd   (%r14), %xmm9          # xmm9 = v2[j]
    mulsd   %xmm7, %xmm9           # xmm9 = u2[i] * v2[j]

    addsd   %xmm9, %xmm8           # xmm8 = u1[i]*v1[j] + u2[i]*v2[j]

    # Add to A[i*n + j]
    movq    %rax, %r14
    imulq   %r10, %r14             # r14 = i*n
    addq    %r15, %r14             # r14 = i*n + j
    leaq    (%rsi, %r14, 8), %r14  # r14 = &A[i*n+j]
    movsd   (%r14), %xmm10
    addsd   %xmm8, %xmm10
    movsd   %xmm10, (%r14)

    incq    %r15
    jmp     .Lphase1_j

.Lphase1_j_done:
    incq    %rax
    jmp     .Lphase1_i

.Lphase1_done:
    # ================================================================
    # Phase 2: x += beta * (A^T * y) + z
    # ================================================================
    # For each i: x[i] += beta * (sum_j A[j*n+i] * y[j]) + z[i]
    movq    $0, %rax

.Lphase2_i:
    cmpq    %r10, %rax
    jge     .Lphase2_done

    # Compute t = sum_j A[j*n + i] * y[j]
    xorps   %xmm6, %xmm6           # xmm6 = 0.0

    movq    $0, %rcx

.Lphase2_j:
    cmpq    %r10, %rcx
    jge     .Lphase2_j_done

    # A[j*n + i]
    movq    %rcx, %r14
    imulq   %r10, %r14
    addq    %rax, %r14
    leaq    (%rsi, %r14, 8), %r14
    movsd   (%r14), %xmm7

    # y[j]
    leaq    (%r13, %rcx, 8), %r14
    movsd   (%r14), %xmm8

    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm6

    incq    %rcx
    jmp     .Lphase2_j

.Lphase2_j_done:
    # x[i] += beta * t + z[i]
    mulsd   %xmm5, %xmm6           # xmm6 = beta * t

    leaq    (%rbx, %rax, 8), %r14
    movsd   (%r14), %xmm8
    addsd   %xmm8, %xmm6

    leaq    (%r12, %rax, 8), %r14
    movsd   (%r14), %xmm10
    addsd   %xmm6, %xmm10
    movsd   %xmm10, (%r14)

    incq    %rax
    jmp     .Lphase2_i

.Lphase2_done:
    # ================================================================
    # Phase 3: w += alpha * (A * x)
    # ================================================================
    # For each i: w[i] += alpha * (sum_j A[i*n+j] * x[j])
    movq    $0, %rax

.Lphase3_i:
    cmpq    %r10, %rax
    jge     .Lphase3_done

    # Row i of A starts at A + i*n*8
    movq    %rax, %r14
    imulq   %r10, %r14
    leaq    (%rsi, %r14, 8), %r14

    # Compute t = sum_j A[i*n+j] * x[j]
    xorps   %xmm6, %xmm6           # xmm6 = 0.0

    movq    $0, %rcx

.Lphase3_j:
    cmpq    %r10, %rcx
    jge     .Lphase3_j_done

    # A[i*n + j]
    leaq    (%r14, %rcx, 8), %r15
    movsd   (%r15), %xmm7

    # x[j]
    leaq    (%r12, %rcx, 8), %r14
    movsd   (%r14), %xmm8

    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm6

    incq    %rcx
    jmp     .Lphase3_j

.Lphase3_j_done:
    # w[i] += alpha * t
    mulsd   %xmm4, %xmm6

    leaq    (%r11, %rax, 8), %r14
    movsd   (%r14), %xmm10
    addsd   %xmm6, %xmm10
    movsd   %xmm10, (%r14)

    incq    %rax
    jmp     .Lphase3_i

.Lphase3_done:
.Ldone:
    popq    %rbx
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

	.size gemver, .-gemver
