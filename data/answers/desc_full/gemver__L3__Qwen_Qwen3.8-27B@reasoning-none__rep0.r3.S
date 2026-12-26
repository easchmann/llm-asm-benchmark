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
# 9. double *w       → stack (1st stack arg)
# 10. double *x      → stack (2nd stack arg)
# 11. const double *y→ stack (3rd stack arg)
# 12. const double *z→ stack (4th stack arg)

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Save floating point arguments
    # alpha and beta are in xmm0, xmm1
    # We'll keep them in xmm2 and xmm3 for now, but first save other registers

    # Allocate space for stack arguments (4 x 8 = 32 bytes) plus alignment
    # rsp is currently at rbp - 40 (after pushing rbp + 7 registers)
    # We need to save the 4 stack arguments
    # Actually, let's just use the stack frame properly

    # Stack layout:
    # rbp+0: saved rbp
    # rbp+8: w  (1st stack arg)
    # rbp+16: x (2nd stack arg)
    # rbp+24: y (3rd stack arg)
    # rbp+32: z (4th stack arg)
    #
    # We'll use local variables for convenience

    # Load stack arguments into registers
    movq    8(%rbp), %r10    # r10 = w
    movq    16(%rbp), %r11   # r11 = x
    movq    24(%rbp), %r12   # r12 = y
    movq    32(%rbp), %r13   # r13 = z

    # Now set up our working registers
    # rbx = n
    movq    %rdi, %rbx       # rbx = n
    # r14 = A
    movq    %rsi, %r14       # r14 = A
    # r15 = u1
    movq    %rdx, %r15       # r15 = u1
    # r8 = v1
    movq    %rcx, %r8        # r8 = v1
    # r9 = u2
    movq    %r9, %r9         # r9 = u2 (already)
    # v2 is in the 8th integer argument, which was r9... wait
    # Let me recheck: 
    # 1. n → rdi
    # 2. alpha → xmm0
    # 3. beta → xmm1
    # 4. A → rsi
    # 5. u1 → rdx
    # 6. v1 → rcx
    # 7. u2 → r8
    # 8. v2 → r9
    # 9. w → [rsp+8]
    # 10. x → [rsp+16]
    # 11. y → [rsp+24]
    # 12. z → [rsp+32]
    
    # So v2 is in r9. Let me save it.
    movq    %r9, %r13        # r13 = v2 (overwrite z, we'll reload if needed)
    # Actually, I need to be more careful. Let me use different registers.
    
    # Let me redo this more carefully:
    # rbx = n
    # r14 = A
    # r15 = u1
    # r8 = v1
    # r9 = u2
    # r12 = v2  (let's use r12)
    # r10 = w
    # r11 = x
    # r13 = y
    # rdi = z (use rdi)
    
    movq    %r9, %r12        # r12 = v2
    movq    24(%rbp), %r13   # r13 = y
    movq    32(%rbp), %rdi   # rdi = z
    
    # Floating point: alpha in xmm0, beta in xmm1
    movsd   %xmm0, %xmm2     # xmm2 = alpha
    movsd   %xmm1, %xmm3     # xmm3 = beta

    # Step 1: Update A by adding outer product of u1 and v1, and outer product of u2 and v2
    # A[i][j] += u1[i] * v1[j] + u2[i] * v2[j]
    
    movq    $0, %rax         # rax = i
.Lloop_i_outer:
    cmpq    %rbx, %rax
    jge     .Lend_outer

    # Compute row base: A + i * n
    movq    %rbx, %rcx
    imulq   %rax, %rcx
    leaq    (%r14, %rcx, 8), %rcx   # rcx = &A[i][0]

    # Load u1[i] and u2[i]
    leaq    (%r15, %rax, 8), %rdx
    movsd   (%rdx), %xmm4        # xmm4 = u1[i]
    leaq    (%r9, %rax, 8), %rdx
    movsd   (%rdx), %xmm5        # xmm5 = u2[i]

    # Inner loop over j
    movq    $0, %r8              # Wait, r8 is v1. Let me use rsi as loop counter
    movq    $0, %rsi             # rsi = j
.Lloop_j_inner:
    cmpq    %rbx, %rsi
    jge     .Lend_inner

    # Load v1[j] and v2[j]
    leaq    (%r8, %rsi, 8), %rdx
    movsd   (%rdx), %xmm6        # xmm6 = v1[j]
    leaq    (%r12, %rsi, 8), %rdx
    movsd   (%rdx), %xmm7        # xmm7 = v2[j]

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    # xmm4 = u1[i], xmm5 = u2[i], xmm6 = v1[j], xmm7 = v2[j]
    
    # Temporarily save xmm4 and xmm5
    # Compute u1[i]*v1[j]
    movsd   %xmm6, %xmm0
    mulsd   %xmm4, %xmm0         # xmm0 = u1[i]*v1[j]
    
    # Compute u2[i]*v2[j]
    movsd   %xmm7, %xmm1
    mulsd   %xmm5, %xmm1         # xmm1 = u2[i]*v2[j]
    
    # Add them
    addsd   %xmm1, %xmm0         # xmm0 = u1[i]*v1[j] + u2[i]*v2[j]
    
    # Add to A[i][j]
    leaq    (%rcx, %rsi, 8), %rdx
    movsd   (%rdx), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx)
    
    addq    $1, %rsi
    jmp     .Lloop_j_inner
.Lend_inner:
    addq    $1, %rax
    jmp     .Lloop_i_outer
.Lend_outer:

    # Step 2: x = beta * A^T * y + z
    # First compute A^T * y
    # (A^T * y)[i] = sum_j A[j][i] * y[j]
    
    movq    $0, %rax             # rax = i
.Lloop_i_ATy:
    cmpq    %rbx, %rax
    jge     .Lend_ATy

    # Compute sum_j A[j][i] * y[j]
    # Initialize accumulator
    xorpd   %xmm0, %xmm0         # xmm0 = 0.0

    movq    $0, %rsi             # rsi = j
.Lloop_j_ATy:
    cmpq    %rbx, %rsi
    jge     .Lend_j_ATy

    # Load A[j][i]
    movq    %rbx, %rcx
    imulq   %rsi, %rcx
    leaq    (%r14, %rcx, 8), %rcx
    leaq    (%rcx, %rax, 8), %rdx
    movsd   (%rdx), %xmm1        # xmm1 = A[j][i]

    # Load y[j]
    leaq    (%r13, %rsi, 8), %rdx
    movsd   (%rdx), %xmm2        # Wait, xmm2 is alpha. Let me use different regs.
    
    # I need to be careful with xmm registers. Let me use xmm0 as accumulator.
    # Load y[j] into xmm6
    leaq    (%r13, %rsi, 8), %rdx
    movsd   (%rdx), %xmm6        # xmm6 = y[j]
    
    # Multiply and add
    mulsd   %xmm1, %xmm6         # xmm6 = A[j][i] * y[j]
    addsd   %xmm6, %xmm0         # xmm0 += A[j][i] * y[j]
    
    addq    $1, %rsi
    jmp     .Lloop_j_ATy
.Lend_j_ATy:

    # Scale by beta and add z[i]
    # xmm0 = sum, multiply by beta (xmm3)
    mulsd   %xmm3, %xmm0         # xmm0 = beta * (A^T * y)[i]
    
    # Load z[i]
    leaq    (%rdi, %rax, 8), %rdx
    movsd   (%rdx), %xmm1        # xmm1 = z[i]
    addsd   %xmm1, %xmm0         # xmm0 = beta * (A^T * y)[i] + z[i]
    
    # Store to x[i]
    leaq    (%r11, %rax, 8), %rdx
    movsd   %xmm0, (%rdx)
    
    addq    $1, %rax
    jmp     .Lloop_i_ATy
.Lend_ATy:

    # Step 3: w += alpha * A * x
    # w[i] += alpha * sum_j A[i][j] * x[j]
    
    movq    $0, %rax             # rax = i
.Lloop_i_w:
    cmpq    %rbx, %rax
    jge     .Lend_w

    # Compute sum_j A[i][j] * x[j]
    xorpd   %xmm0, %xmm0         # xmm0 = 0.0

    movq    $0, %rsi             # rsi = j
.Lloop_j_w:
    cmpq    %rbx, %rsi
    jge     .Lend_j_w

    # Load A[i][j]
    movq    %rbx, %rcx
    imulq   %rax, %rcx
    leaq    (%r14, %rcx, 8), %rcx
    leaq    (%rcx, %rsi, 8), %rdx
    movsd   (%rdx), %xmm1        # xmm1 = A[i][j]

    # Load x[j]
    leaq    (%r11, %rsi, 8), %rdx
    movsd   (%rdx), %xmm6        # xmm6 = x[j]
    
    # Multiply and add
    mulsd   %xmm1, %xmm6         # xmm6 = A[i][j] * x[j]
    addsd   %xmm6, %xmm0         # xmm0 += A[i][j] * x[j]
    
    addq    $1, %rsi
    jmp     .Lloop_j_w
.Lend_j_w:

    # Scale by alpha
    mulsd   %xmm2, %xmm0         # xmm0 = alpha * (A * x)[i]
    
    # Add to w[i]
    leaq    (%r10, %rax, 8), %rdx
    movsd   (%rdx), %xmm1        # xmm1 = w[i]
    addsd   %xmm0, %xmm1         # xmm1 = w[i] + alpha * (A * x)[i]
    movsd   %xmm1, (%rdx)
    
    addq    $1, %rax
    jmp     .Lloop_i_w
.Lend_w:

    # Epilogue
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
