	.text
	.globl gemver
	.type gemver, @function
	.p2align 4

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# x86-64 System V calling convention:
# Integer/pointer args: rdi, rsi, rdx, rcx, r8, r9, then stack
# Float args: xmm0-xmm7
#
# Args:
# 1. long n          → rdi
# 2. double alpha    → xmm0
# 3. double beta     → xmm1
# 4. double *A       → rsi
# 5. const double *u1→ rdx
# 6. const double *v1→ rcx
# 7. const double *u2→ r8
# 8. const double *v2→ r9
# 9. double *w       → [rsp+8]
# 10. double *x      → [rsp+16]
# 11. const double *y→ [rsp+24]
# 12. const double *z→ [rsp+32]

gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Args on entry:
    # rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    # [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z
    # After 6 pushes, original stack args at [rsp+48+8], [rsp+48+16], [rsp+48+24], [rsp+48+32]

    movq    %rdi, %rbx       # rbx = n
    movq    %rsi, %r14       # r14 = A
    movq    %rdx, %r15       # r15 = u1
    movq    %rcx, %r12       # r12 = v1
    movq    %r8,  %r13       # r13 = u2
    # r9 = v2 (keep)
    movq    56(%rsp), %r10   # r10 = w
    movq    64(%rsp), %r11   # r11 = x
    movq    72(%rsp), %rdi   # rdi = y
    movq    80(%rsp), %rsi   # rsi = z

    movsd   %xmm0, %xmm2     # xmm2 = alpha
    movsd   %xmm1, %xmm3     # xmm3 = beta

    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorl    %ecx, %ecx       # rcx = i = 0
.Lstep1_i:
    cmpq    %rbx, %rcx
    jge     .Lstep1_done

    # Compute row offset: i * n
    movq    %rcx, %rax
    imulq   %rbx, %rax       # rax = i * n (in elements)
    leaq    (%r14, %rax, 8), %rdx  # rdx = &A[i][0]

    # Load u1[i] and u2[i]
    leaq    (%r15, %rcx, 8), %rax
    movsd   (%rax), %xmm4     # xmm4 = u1[i]
    leaq    (%r13, %rcx, 8), %rax
    movsd   (%rax), %xmm5     # xmm5 = u2[i]

    # Inner loop: j = 0 to n-1
    # Use r8 for j (r8 was u2, now saved in r13, so r8 is free)
    xorl    %r8d, %r8d       # r8 = j = 0
.Lstep1_j:
    cmpq    %rbx, %r8
    jge     .Lstep1_i_next

    # Load v1[j] and v2[j]
    leaq    (%r12, %r8, 8), %rax
    movsd   (%rax), %xmm6     # xmm6 = v1[j]
    leaq    (%r9, %r8, 8), %rax
    movsd   (%rax), %xmm7     # xmm7 = v2[j]

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    mulsd   %xmm4, %xmm6      # xmm6 = u1[i]*v1[j]
    mulsd   %xmm5, %xmm7      # xmm7 = u2[i]*v2[j]
    addsd   %xmm6, %xmm7      # xmm7 = u1[i]*v1[j] + u2[i]*v2[j]

    # A[i][j] += xmm7
    leaq    (%rdx, %r8, 8), %rax
    movsd   (%rax), %xmm0
    addsd   %xmm7, %xmm0
    movsd   %xmm0, (%rax)

    incq    %r8
    jmp     .Lstep1_j
.Lstep1_i_next:
    incq    %rcx
    jmp     .Lstep1_i
.Lstep1_done:

    # Step 2: x[i] = beta * (A^T * y)[i] + z[i]
    # (A^T * y)[i] = sum_j A[j][i] * y[j]
    xorl    %ecx, %ecx       # rcx = i = 0
.Lstep2_i:
    cmpq    %rbx, %rcx
    jge     .Lstep2_done

    # Accumulator for dot product
    xorpd   %xmm0, %xmm0     # xmm0 = 0

    # Use r8 for j loop
    xorl    %r8d, %r8d       # r8 = j = 0
.Lstep2_j:
    cmpq    %rbx, %r8
    jge     .Lstep2_j_done

    # A[j][i] is at A + j*n + i
    movq    %r8, %rax
    imulq   %rbx, %rax       # rax = j*n
    addq    %rcx, %rax       # rax = j*n + i
    leaq    (%r14, %rax, 8), %rax
    movsd   (%rax), %xmm1     # xmm1 = A[j][i]

    # y[j]
    leaq    (%rdi, %r8, 8), %rax
    movsd   (%rax), %xmm6     # xmm6 = y[j]

    mulsd   %xmm1, %xmm6      # xmm6 = A[j][i] * y[j]
    addsd   %xmm6, %xmm0     # xmm0 += A[j][i] * y[j]

    incq    %r8
    jmp     .Lstep2_j
.Lstep2_j_done:

    # x[i] = beta * xmm0 + z[i]
    mulsd   %xmm3, %xmm0     # xmm0 = beta * (A^T * y)[i]

    leaq    (%rsi, %rcx, 8), %rax
    movsd   (%rax), %xmm1     # xmm1 = z[i]
    addsd   %xmm1, %xmm0     # xmm0 = beta * (A^T * y)[i] + z[i]

    leaq    (%r11, %rcx, 8), %rax
    movsd   %xmm0, (%rax)

    incq    %rcx
    jmp     .Lstep2_i
.Lstep2_done:

    # Step 3: w[i] += alpha * (A * x)[i]
    # (A * x)[i] = sum_j A[i][j] * x[j]
    xorl    %ecx, %ecx       # rcx = i = 0
.Lstep3_i:
    cmpq    %rbx, %rcx
    jge     .Lstep3_done

    xorpd   %xmm0, %xmm0     # accumulator = 0

    # Use r8 for j loop
    xorl    %r8d, %r8d       # r8 = j = 0
.Lstep3_j:
    cmpq    %rbx, %r8
    jge     .Lstep3_j_done

    # A[i][j] = A + i*n + j
    movq    %rcx, %rax
    imulq   %rbx, %rax       # rax = i*n
    addq    %r8, %rax        # rax = i*n + j
    leaq    (%r14, %rax, 8), %rax
    movsd   (%rax), %xmm1     # xmm1 = A[i][j]

    # x[j]
    leaq    (%r11, %r8, 8), %rax
    movsd   (%rax), %xmm6     # xmm6 = x[j]

    mulsd   %xmm1, %xmm6      # xmm6 = A[i][j] * x[j]
    addsd   %xmm6, %xmm0     # xmm0 += A[i][j] * x[j]

    incq    %r8
    jmp     .Lstep3_j
.Lstep3_j_done:

    # w[i] += alpha * xmm0
    mulsd   %xmm2, %xmm0     # xmm0 = alpha * (A * x)[i]

    leaq    (%r10, %rcx, 8), %rax
    movsd   (%rax), %xmm1     # xmm1 = w[i]
    addsd   %xmm0, %xmm1     # xmm1 = w[i] + alpha * (A * x)[i]
    movsd   %xmm1, (%rax)

    incq    %rcx
    jmp     .Lstep3_i
.Lstep3_done:

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
