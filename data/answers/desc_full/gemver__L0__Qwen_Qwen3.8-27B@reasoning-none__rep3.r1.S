    .text
    .globl gemver
    .type gemver, @function

# gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
#
# System V x86-64 calling convention:
#   %rdi = n
#   %rsi = alpha (double)
#   %rdx = beta (double)
#   %rcx = A
#   %r8  = u1
#   %r9  = v1
#   (%rsp+8)  = u2
#   (%rsp+16) = v2
#   (%rsp+24) = w
#   (%rsp+32) = x
#   (%rsp+40) = y
#   (%rsp+48) = z

gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After 6 pushes, rsp has moved down by 48 bytes.
    # Original stack layout (before pushes):
    #   old_rsp+0: return address
    #   old_rsp+8: u2
    #   old_rsp+16: v2
    #   old_rsp+24: w
    #   old_rsp+32: x
    #   old_rsp+40: y
    #   old_rsp+48: z
    #
    # After 6 pushes (each 8 bytes), new rsp = old_rsp - 48
    # So:
    #   rsp+0:  saved r15
    #   rsp+8:  saved r14
    #   rsp+16: saved r13
    #   rsp+24: saved r12
    #   rsp+32: saved rbx
    #   rsp+40: saved rbp
    #   rsp+48: return address
    #   rsp+56: u2
    #   rsp+64: v2
    #   rsp+72: w
    #   rsp+80: x
    #   rsp+88: y
    #   rsp+96: z

    # Load arguments
    movq    %rdi, %r12            # r12 = n
    movq    %rsi, %r13            # r13 = alpha (as integer bit pattern, but we need it as double)
    # Actually, alpha and beta are doubles passed in registers. In System V, doubles go in xmm registers.
    # Wait - the signature says double alpha, double beta. In System V ABI, floating point args go in xmm0, xmm1.
    # Let me re-check: the function signature is void gemver(long n, double alpha, double beta, ...)
    # So:
    #   %rdi = n (long/int)
    #   %xmm0 = alpha (double)
    #   %xmm1 = beta (double)
    #   %rcx = A
    #   %r8 = u1
    #   %r9 = v1
    #   stack: u2, v2, w, x, y, z

    # I made an error above. Let me fix the loading.
    # n is in rdi, alpha in xmm0, beta in xmm1
    # A in rcx, u1 in r8, v1 in r9

    movq    %rdi, %r12            # r12 = n
    # xmm0 = alpha, xmm1 = beta (already there)
    movq    %rcx, %r13            # r13 = A
    movq    %r8,  %r14            # r14 = u1
    movq    %r9,  %r15            # r15 = v1

    # Load from stack (after 6 pushes, rsp is old_rsp - 48)
    movq    56(%rsp), %rbx        # rbx = u2
    movq    64(%rsp), %r8         # r8 = v2 (reuse)
    movq    72(%rsp), %r9         # r9 = w (reuse)
    movq    80(%rsp), %rcx        # rcx = x (reuse)
    movq    88(%rsp), %rdx        # rdx = y (reuse)
    movq    96(%rsp), %rsi        # rsi = z (reuse)

    # Now:
    # r12 = n
    # xmm0 = alpha
    # xmm1 = beta
    # r13 = A
    # r14 = u1
    # r15 = v1
    # rbx = u2
    # r8  = v2
    # r9  = w
    # rcx = x
    # rdx = y
    # rsi = z

    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # for i in 0..n-1:
    #   for j in 0..n-1:
    #     A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]

    xorl    %eax, %eax            # i = 0
.Lphase1_i:
    cmpq    %rax, %r12
    jge     .Lphase1_done

    # Compute row offset: i * n * 8 bytes
    movq    %rax, %r11
    imulq   %r12, %r11            # r11 = i * n
    shlq    $3, %r11              # r11 = i * n * 8
    addq    %r13, %r11            # r11 = &A[i*n] = row start

    # Load u1[i] and u2[i]
    leaq    (, %rax, 8), %r10     # r10 = i * 8
    movsd   (%r14, %r10), %xmm2   # xmm2 = u1[i]
    movsd   (%rbx, %r10), %xmm3   # xmm3 = u2[i]

    # Inner loop
    xorl    %ecx, %ecx            # j = 0
.Lphase1_j:
    cmpq    %rcx, %r12
    jge     .Lphase1_i_next

    leaq    (, %rcx, 8), %r10     # r10 = j * 8

    # Load v1[j] and v2[j]
    movsd   (%r15, %r10), %xmm4   # xmm4 = v1[j]
    movsd   (%r8,  %r10), %xmm5   # xmm5 = v2[j]

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    movsd   %xmm2, %xmm6          # xmm6 = u1[i]
    mulsd   %xmm4, %xmm6          # xmm6 = u1[i] * v1[j]
    mulsd   %xmm3, %xmm5          # xmm5 = u2[i] * v2[j]
    addsd   %xmm5, %xmm6          # xmm6 = u1[i]*v1[j] + u2[i]*v2[j]

    # A[i*n+j] += xmm6
    addsd   %xmm6, (%r11, %r10)

    incq    %rcx
    jmp     .Lphase1_j

.Lphase1_i_next:
    incq    %rax
    jmp     .Lphase1_i

.Lphase1_done:

    # Phase 2: x[i] += beta * sum_j A[j*n+i] * y[j]
    # for i in 0..n-1:
    #   acc = 0
    #   for j in 0..n-1:
    #     acc += A[j*n+i] * y[j]
    #   x[i] += beta * acc

    xorl    %eax, %eax            # i = 0
.Lphase2_i:
    cmpq    %rax, %r12
    jge     .Lphase2_done

    # acc = 0
    xorpd   %xmm2, %xmm2

    # Inner loop j
    xorl    %ecx, %ecx            # j = 0
.Lphase2_j:
    cmpq    %rcx, %r12
    jge     .Lphase2_i_next

    # Compute A[j*n+i] = A + (j*n + i) * 8
    movq    %rcx, %r11
    imulq   %r12, %r11            # r11 = j * n
    addq    %rax, %r11            # r11 = j*n + i
    shlq    $3, %r11              # r11 = (j*n+i) * 8
    addq    %r13, %r11            # r11 = &A[j*n+i]

    leaq    (, %rcx, 8), %r10     # r10 = j * 8

    # Load A[j*n+i] and y[j]
    movsd   (%r11), %xmm3         # xmm3 = A[j*n+i]
    movsd   (%rdx, %r10), %xmm4   # xmm4 = y[j]

    mulsd   %xmm4, %xmm3          # xmm3 = A[j*n+i] * y[j]
    addsd   %xmm3, %xmm2          # acc += ...

    incq    %rcx
    jmp     .Lphase2_j

.Lphase2_i_next:
    # x[i] += beta * acc
    mulsd   %xmm1, %xmm2          # xmm2 = beta * acc
    leaq    (, %rax, 8), %r10     # r10 = i * 8
    addsd   %xmm2, (%rcx, %r10)   # x[i] += ...

    incq    %rax
    jmp     .Lphase2_i

.Lphase2_done:

    # Phase 3: x[i] += z[i]
    xorl    %eax, %eax            # i = 0
.Lphase3_i:
    cmpq    %rax, %r12
    jge     .Lphase3_done

    leaq    (, %rax, 8), %r10     # r10 = i * 8
    movsd   (%rsi, %r10), %xmm2   # xmm2 = z[i]
    addsd   %xmm2, (%rcx, %r10)   # x[i] += z[i]

    incq    %rax
    jmp     .Lphase3_i

.Lphase3_done:

    # Phase 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
    # for i in 0..n-1:
    #   acc = 0
    #   for j in 0..n-1:
    #     acc += A[i*n+j] * x[j]
    #   w[i] += alpha * acc

    xorl    %eax, %eax            # i = 0
.Lphase4_i:
    cmpq    %rax, %r12
    jge     .Lphase4_done

    # acc = 0
    xorpd   %xmm2, %xmm2

    # Row pointer: A + i*n*8
    movq    %rax, %r11
    imulq   %r12, %r11
    shlq    $3, %r11
    addq    %r13, %r11            # r11 = &A[i*n] = row start

    # Inner loop j
    xorl    %ecx, %ecx            # j = 0
.Lphase4_j:
    cmpq    %rcx, %r12
    jge     .Lphase4_i_next

    leaq    (, %rcx, 8), %r10     # r10 = j * 8

    # Load A[i*n+j] and x[j]
    movsd   (%r11, %r10), %xmm3   # xmm3 = A[i*n+j]
    movsd   (%rcx, %r10), %xmm4   # xmm4 = x[j]

    mulsd   %xmm4, %xmm3          # xmm3 = A[i*n+j] * x[j]
    addsd   %xmm3, %xmm2          # acc += ...

    incq    %rcx
    jmp     .Lphase4_j

.Lphase4_i_next:
    # w[i] += alpha * acc
    mulsd   %xmm0, %xmm2          # xmm2 = alpha * acc
    leaq    (, %rax, 8), %r10     # r10 = i * 8
    addsd   %xmm2, (%r9, %r10)    # w[i] += ...

    incq    %rax
    jmp     .Lphase4_i

.Lphase4_done:

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
