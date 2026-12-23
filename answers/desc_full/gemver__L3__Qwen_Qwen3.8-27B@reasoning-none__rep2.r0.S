	.text
	.globl gemver
	.type gemver, @function

# void gemver(long n, double alpha, double beta,
#             double *A, const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Register assignments at entry:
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

    # Set up local variables
    # %r10 = n
    movq    %rdi, %r10

    # %r11 = w
    movq    88(%rbp), %r11
    # %r12 = x
    movq    96(%rbp), %r12
    # %r13 = y
    movq    104(%rbp), %r13
    # %rbx = z
    movq    112(%rbp), %rbx

    # Save alpha and beta
    # %xmm4 = alpha
    movsd   %xmm0, %xmm4
    # %xmm5 = beta
    movsd   %xmm1, %xmm5

    # Check n
    cmpq    $0, %r10
    jle     .Ldone

    # ================================================================
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ================================================================
    # i from 0 to n-1
    movq    $0, %rax

.Lphase1_i:
    cmpq    %r10, %rax
    jge     .Lphase1_done

    # Load u1[i] and u2[i]
    leaq    (%rdx, %rax, 8), %r8
    movsd   (%r8), %xmm6          # xmm6 = u1[i]

    leaq    (%r8, %rax, 8), %r9   # Wait, %r8 was just set to &u1[i]. 
    # Let me fix: u2 is at original %r8. But I overwrote it.
    # Let me use different registers.

    # Let me restart the register usage for Phase 1.
    # I'll load u1[i] into xmm6 and u2[i] into xmm7.
    # Then for each j, load v1[j] and v2[j], compute products, add to A.

    # Reload u1[i]
    leaq    (%rdx, %rax, 8), %r8
    movsd   (%r8), %xmm6

    # u2[i] - u2 was in original %r8, but I need to access it.
    # The original %r8 is still in the stack? No, it's a caller-saved register.
    # But we haven't modified %r8 yet in this function... wait, we did above.
    # Let me be more careful. At the start of Phase 1, %r8 still holds u2.
    # But in my code above, I did: leaq (%rdx, %rax, 8), %r8 which overwrote it.
    # Let me use a different register for the address.

    # Let me use %r14 for temporary addresses in Phase 1.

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
    addsd   %xmm8, (%r14)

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
    movsd   $0, %xmm6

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
    addsd   %xmm6, (%r14)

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
    movsd   $0, %xmm6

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
    addsd   %xmm6, (%r14)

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
