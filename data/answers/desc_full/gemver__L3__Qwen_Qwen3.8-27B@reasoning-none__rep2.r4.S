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
#   [%rsp]   = w
#   [%rsp+8] = x
#   [%rsp+16] = y
#   [%rsp+24] = z

gemver:
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # n is at 40(%rbp) (after 5 pushes + rbp)
    # w is at 48(%rbp)
    # x is at 56(%rbp)
    # y is at 64(%rbp)
    # z is at 72(%rbp)
    # Let's recompute:
    # Entry rsp -> w, w+8->x, w+16->y, w+24->z
    # push %rbp: rsp->old_rbp, old_rbp at [rsp], old rsp at [rsp+8]
    # mov %rsp, %rbp: rbp = rsp
    # So old rsp (which was w) is at rbp+8
    # push %r15: r15 at rbp-8
    # push %r14: r14 at rbp-16
    # push %r13: r13 at rbp-24
    # push %r12: r12 at rbp-32
    # push %rbx: rbx at rbp-40
    # So:
    # w at rbp+8
    # x at rbp+16
    # y at rbp+24
    # z at rbp+32
    # n at rbp+40 (because rdi is a register, not on stack)
    
    # Load n
    movq    40(%rbp), %r10        # %r10 = n
    # Load w, x, y, z
    movq    8(%rbp), %r11         # %r11 = w
    movq    16(%rbp), %r12        # %r12 = x
    movq    24(%rbp), %r13        # %r13 = y
    movq    32(%rbp), %rbx        # %rbx = z

    # Save alpha and beta
    movsd   %xmm0, %xmm4          # %xmm4 = alpha
    movsd   %xmm1, %xmm5          # %xmm5 = beta

    # Check n
    cmpq    $0, %r10
    jle     .Ldone

    # ================================================================
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ================================================================
    # i from 0 to n-1
    xorq    %rax, %rax            # i = 0

.Lphase1_i:
    cmpq    %r10, %rax
    jge     .Lphase1_done

    # Load u1[i] and u2[i]
    leaq    (%rdx, %rax, 8), %r14
    movsd   (%r14), %xmm6          # xmm6 = u1[i]

    leaq    (%r8,  %rax, 8), %r14
    movsd   (%r14), %xmm7          # xmm7 = u2[i]

    # j from 0 to n-1
    xorq    %r15, %r15            # j = 0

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
    xorq    %rax, %rax            # i = 0

.Lphase2_i:
    cmpq    %r10, %rax
    jge     .Lphase2_done

    # Compute t = sum_j A[j*n + i] * y[j]
    xorps   %xmm6, %xmm6           # xmm6 = 0.0

    xorq    %rcx, %rcx            # j = 0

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
    xorq    %rax, %rax            # i = 0

.Lphase3_i:
    cmpq    %r10, %rax
    jge     .Lphase3_done

    # Row i of A starts at A + i*n*8
    movq    %rax, %r14
    imulq   %r10, %r14
    leaq    (%rsi, %r14, 8), %r14

    # Compute t = sum_j A[i*n+j] * x[j]
    xorps   %xmm6, %xmm6           # xmm6 = 0.0

    xorq    %rcx, %rcx            # j = 0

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
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

	.size gemver, .-gemver
