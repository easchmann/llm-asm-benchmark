    .text
    .globl gemver
    .type gemver, @function

# System V AMD64 calling convention:
# %rdi = n
# %rsi = alpha (as xmm)
# %rdx = beta (as xmm)
# %rcx = A
# %r8  = u1
# %r9  = v1
# [rsp+8]  = u2
# [rsp+16] = v2
# [rsp+24] = w
# [rsp+32] = x
# [rsp+40] = y
# [rsp+48] = z

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10

    # After 7 pushes, stack layout:
    # rbp -> old rbp
    # rbp+8  = u2
    # rbp+16 = v2
    # rbp+24 = w
    # rbp+32 = x
    # rbp+40 = y
    # rbp+48 = z

    # Save scalar arguments
    movq    %rdi, %rax        # rax = n

    # Load stack arguments
    movq    8(%rbp), %r12     # r12 = u2
    movq    16(%rbp), %r13    # r13 = v2
    movq    24(%rbp), %r14    # r14 = w
    movq    32(%rbp), %r15    # r15 = x

    # Load alpha and beta into XMM registers
    # alpha was in %rsi (bit pattern in XMM), we need to reload
    # Actually, in System V, doubles are passed in XMM registers.
    # Let me re-examine: the problem says "long n, double alpha, double beta..."
    # For 128-bit floating point, they are passed in xmm0, xmm1, ...
    # But the calling convention for mixed types:
    # rdi = n (integer)
    # Then doubles go in xmm0, xmm1, etc.
    # So:
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = A
    # r8 = u1
    # r9 = v1
    # Then stack: u2, v2, w, x, y, z

    # Save alpha and beta
    movsd   %xmm0, 56(%rbp)   # save alpha
    movsd   %xmm1, 64(%rbp)   # save beta

    # Now:
    # %rax = n
    # %rcx = A
    # %r8 = u1
    # %r9 = v1
    # %r12 = u2
    # %r13 = v2
    # %r14 = w
    # %r15 = x
    # [rbp+40] = y
    # [rbp+48] = z
    # [rbp+56] = alpha
    # [rbp+64] = beta

    # ============================================================
    # Step 1: A = A + u1 v1^T + u2 v2^T
    # A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================

    movq    $0, %rbx          # i = 0

.Lrow_loop:
    cmpq    %rax, %rbx
    jge     .Lrow_loop_done

    # Pre-compute row pointer: A + i*n*8
    movq    %rax, %rdi
    imulq   %rbx, %rdi        # rdi = i * n
    leaq    (%rcx, %rdi, 8), %rdi  # rdi = &A[i*n]

    # Load u1[i] and u2[i] into xmm4 and xmm5
    movsd   (%r8, %rbx, 8), %xmm4    # xmm4 = u1[i]
    movsd   (%r12, %rbx, 8), %xmm5   # xmm5 = u2[i]

    # Inner loop over j
    movq    $0, %rsi          # j = 0

.Lcol_loop:
    cmpq    %rax, %rsi
    jge     .Lcol_loop_done

    # v1[j] at %r9 + 8*rsi
    # v2[j] at %r13 + 8*rsi
    # A[i*n + j] at %rdi + 8*rsi

    movsd   (%r9, %rsi, 8), %xmm2    # xmm2 = v1[j]
    movsd   (%r13, %rsi, 8), %xmm3   # xmm3 = v2[j]

    # Compute u1[i] * v1[j] + u2[i] * v2[j]
    movsd   %xmm4, %xmm6
    mulsd   %xmm2, %xmm6              # xmm6 = u1[i] * v1[j]
    movsd   %xmm5, %xmm7
    mulsd   %xmm3, %xmm7              # xmm7 = u2[i] * v2[j]
    addsd   %xmm7, %xmm6              # xmm6 = u1[i]*v1[j] + u2[i]*v2[j]

    # A[i*n + j] += xmm6
    movsd   (%rdi, %rsi, 8), %xmm0
    addsd   %xmm6, %xmm0
    movsd   %xmm0, (%rdi, %rsi, 8)

    incq    %rsi
    jmp     .Lcol_loop

.Lcol_loop_done:
    incq    %rbx
    jmp     .Lrow_loop

.Lrow_loop_done:

    # ============================================================
    # Step 2: x = x + beta * A^T * y + z
    # (A^T * y)[i] = sum_{j=0}^{n-1} A[j*n + i] * y[j]
    # x[i] += beta * (A^T * y)[i] + z[i]
    # ============================================================

    # y is at [rbp+40], z is at [rbp+48]
    # beta is at [rbp+64]

    movq    $0, %rbx          # i = 0

.Lstep2_outer:
    cmpq    %rax, %rbx
    jge     .Lstep2_outer_done

    # Compute (A^T * y)[rbx] = sum_{j=0}^{n-1} A[j*n + rbx] * y[j]
    xorps   %xmm0, %xmm0      # xmm0 = 0.0 (accumulator)

    movq    $0, %rsi          # j = 0

.Lstep2_inner:
    cmpq    %rax, %rsi
    jge     .Lstep2_inner_done

    # A[j*n + i] where j=%rsi, i=%rbx
    # Address = A + 8*(rsi * n + rbx)
    movq    %rsi, %r11
    imulq   %rax, %r11        # r11 = j * n
    addq    %rbx, %r11        # r11 = j*n + i

    # Load y[j]: y is at [rbp+40]
    leaq    40(%rbp), %r10
    leaq    (%r10, %rsi, 8), %r10  # r10 = &y[j]
    movsd   (%r10), %xmm1         # xmm1 = y[j]

    # Load A[j*n + i]
    leaq    (%rcx, %r11, 8), %r10  # r10 = &A[j*n + i]
    movsd   (%r10), %xmm2         # xmm2 = A[j*n + i]

    mulsd   %xmm1, %xmm2          # xmm2 = A[j*n+i] * y[j]
    addsd   %xmm2, %xmm0          # xmm0 += A[j*n+i] * y[j]

    incq    %rsi
    jmp     .Lstep2_inner

.Lstep2_inner_done:
    # xmm0 = (A^T * y)[i]
    # x[i] += beta * xmm0 + z[i]

    # Load z[i]: z is at [rbp+48]
    leaq    48(%rbp), %r10
    leaq    (%r10, %rbx, 8), %r10  # r10 = &z[i]
    movsd   (%r10), %xmm1         # xmm1 = z[i]

    # Load beta
    movsd   64(%rbp), %xmm3       # xmm3 = beta

    # Compute beta * xmm0 + xmm1
    mulsd   %xmm3, %xmm0          # xmm0 = beta * (A^T*y)[i]
    addsd   %xmm1, %xmm0          # xmm0 = beta*(A^T*y)[i] + z[i]

    # x[i] += xmm0
    movsd   (%r15, %rbx, 8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r15, %rbx, 8)

    incq    %rbx
    jmp     .Lstep2_outer

.Lstep2_outer_done:

    # ============================================================
    # Step 3: w = w + alpha * A * x
    # (A * x)[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]
    # w[i] += alpha * (A * x)[i]
    # ============================================================

    # alpha is at [rbp+56]

    movq    $0, %rbx          # i = 0

.Lstep3_outer:
    cmpq    %rax, %rbx
    jge     .Lstep3_outer_done

    # Compute (A * x)[rbx] = sum_{j=0}^{n-1} A[rbx*n + j] * x[j]
    xorps   %xmm0, %xmm0      # xmm0 = 0.0 (accumulator)

    # Row pointer for A: A + rbx*n*8
    movq    %rbx, %r11
    imulq   %rax, %r11        # r11 = i * n
    leaq    (%rcx, %r11, 8), %r10  # r10 = &A[i*n]

    movq    $0, %rsi          # j = 0

.Lstep3_inner:
    cmpq    %rax, %rsi
    jge     .Lstep3_inner_done

    # A[i*n + j] at %r10 + 8*rsi
    # x[j] at %r15 + 8*rsi

    movsd   (%r10, %rsi, 8), %xmm1   # xmm1 = A[i*n + j]
    movsd   (%r15, %rsi, 8), %xmm2   # xmm2 = x[j]

    mulsd   %xmm2, %xmm1              # xmm1 = A[i*n+j] * x[j]
    addsd   %xmm1, %xmm0              # xmm0 += A[i*n+j] * x[j]

    incq    %rsi
    jmp     .Lstep3_inner

.Lstep3_inner_done:
    # xmm0 = (A*x)[i]
    # w[i] += alpha * xmm0

    # Load alpha
    movsd   56(%rbp), %xmm3           # xmm3 = alpha
    mulsd   %xmm3, %xmm0              # xmm0 = alpha * (A*x)[i]

    # w[i] += xmm0
    movsd   (%r14, %rbx, 8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r14, %rbx, 8)

    incq    %rbx
    jmp     .Lstep3_outer

.Lstep3_outer_done:

    # Epilogue
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
