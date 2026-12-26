.globl gemver
.text

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Registers:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = u1
#   rcx = v1
#   r8  = u2
#   r9  = v2
#   stack: w, x, y, z

gemver:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $8, %rsp              # align stack

    mov    %rdi, %rbx            # n
    mov    %rsi, %rbp            # A
    mov    %rdx, %r12            # u1
    mov    %rcx, %r13            # v1
    mov    %r8,  %r14            # u2
    mov    %r9,  %r15            # v2

    # Load w, x, y, z from stack
    mov    48(%rsp), %r8         # w
    mov    56(%rsp), %r9         # x
    mov    64(%rsp), %r10        # y
    mov    72(%rsp), %r11        # z

    # Ensure stack alignment: we pushed 6 regs + 1 sub = 56 bytes, stack is 16-byte aligned
    # System V ABI requires 16-byte alignment before call; we're not calling anything so ok.

    # Phase 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # We'll do this by computing row sums over v1 and v2.
    # For each i: compute s = u1[i]*v1[j] + u2[i]*v2[j] for all j, add to A row.
    # We'll vectorize over j with 4 doubles at a time.

    xor    %rbx, %rbx            # i = 0
.L1_outer:
    cmp    %rbx, %rdi
    jge    .L1_done

    # load u1[i] and u2[i] into registers
    movsd  (%r12,%rbx,8), %xmm2  # u1[i]
    movsd  (%r14,%rbx,8), %xmm3  # u2[i]
    vbroadcastsd %xmm2, %ymm4    # u1[i] broadcast
    vbroadcastsd %xmm3, %ymm5    # u2[i] broadcast

    # Compute row pointer: A + i*n
    mov    %rdi, %rax
    imul   %rbx, %rax
    lea    (%rbp,%rax,8), %rcx   # A[i*n]

    # Loop over j in blocks of 4
    xor    %rsi, %rsi            # j = 0
.L1_inner:
    cmp    %rsi, %rdi
    jle    .L1_inner_done

    # Load v1[j..j+3], v2[j..j+3]
    vmovupd (%r13,%rsi,8), %ymm6    # v1[j..j+3]
    vmovupd (%r15,%rsi,8), %ymm7    # v2[j..j+3]

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    vmulpd  %ymm4, %ymm6, %ymm8
    vmulpd  %ymm5, %ymm7, %ymm9
    vaddpd  %ymm9, %ymm8, %ymm8

    # Load current A[i*n+j .. j+3]
    vmovupd (%rcx,%rsi,8), %ymm10
    vaddpd  %ymm10, %ymm8, %ymm8
    vmovupd %ymm8, (%rcx,%rsi,8)

    add    $4, %rsi
    jmp    .L1_inner
.L1_inner_done:
    inc    %rbx
    jmp    .L1_outer
.L1_done:

    # Phase 2: x[i] += beta * sum_j A[j*n+i] * y[j]
    # This is transposed access, so we'll do it conventionally.
    # x[i] += beta * sum_j A[j*n+i] * y[j]
    # Since A is modified, use current values.

    xor    %rbx, %rbx            # i = 0
.L2_outer:
    cmp    %rbx, %rdi
    jge    .L2_done

    # compute sum = 0
    xorpd  %xmm2, %xmm2          # sum = 0.0
    xor    %rsi, %rsi            # j = 0
.L2_inner:
    cmp    %rsi, %rdi
    jle    .L2_inner_done

    # A[j*n+i] = A + (j*n + i)*8
    mov    %rdi, %rax
    imul   %rsi, %rax
    add    %rbx, %rax
    movsd  (%rbp,%rax,8), %xmm3  # A[j*n+i]
    movsd  (%r10,%rsi,8), %xmm4  # y[j]
    mulsd  %xmm4, %xmm3
    addsd  %xmm3, %xmm2          # sum += A[j*n+i]*y[j]

    inc    %rsi
    jmp    .L2_inner
.L2_inner_done:
    mulsd  %xmm1, %xmm2          # beta * sum
    addsd  (%r9,%rbx,8), %xmm2   # + x[i]
    movsd  %xmm2, (%r9,%rbx,8)   # store back

    inc    %rbx
    jmp    .L2_outer
.L2_done:

    # Phase 3: x[i] += z[i]
    xor    %rbx, %rbx
.L3_loop:
    cmp    %rbx, %rdi
    jge    .L3_done
    movsd  (%r11,%rbx,8), %xmm2   # z[i]
    addsd  (%r9,%rbx,8), %xmm2    # x[i] + z[i]
    movsd  %xmm2, (%r9,%rbx,8)
    inc    %rbx
    jmp    .L3_loop
.L3_done:

    # Phase 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
    xor    %rbx, %rbx            # i = 0
.L4_outer:
    cmp    %rbx, %rdi
    jge    .L4_done

    # compute sum = 0
    xorpd  %xmm2, %xmm2          # sum = 0.0
    # A row pointer: A + i*n
    mov    %rdi, %rax
    imul   %rbx, %rax
    lea    (%rbp,%rax,8), %rcx   # A[i*n]

    xor    %rsi, %rsi            # j = 0
.L4_inner:
    cmp    %rsi, %rdi
    jle    .L4_inner_done
    movsd  (%rcx,%rsi,8), %xmm3  # A[i*n+j]
    movsd  (%r9,%rsi,8), %xmm4   # x[j]
    mulsd  %xmm4, %xmm3
    addsd  %xmm3, %xmm2          # sum += A[i*n+j]*x[j]

    inc    %rsi
    jmp    .L4_inner
.L4_inner_done:
    mulsd  %xmm0, %xmm2          # alpha * sum
    addsd  (%r8,%rbx,8), %xmm2   # + w[i]
    movsd  %xmm2, (%r8,%rbx,8)

    inc    %rbx
    jmp    .L4_outer
.L4_done:

    add    $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
