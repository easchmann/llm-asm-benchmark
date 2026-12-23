    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# System V calling convention (x86-64):
# %rdi = n
# %rsi = alpha (double)
# %rdx = beta  (double)
# %rcx = A
# %r8  = u1
# %r9  = v1
# [rsp+0]  = u2
# [rsp+8]  = v2
# [rsp+16] = w
# [rsp+24] = x
# [rsp+32] = y
# [rsp+40] = z

gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    subq    $16, %rsp              # align to 16 bytes (8 pushes = 64 bytes, + 16 = 80, which is 16-aligned)

    # Before function entry, rsp pointed to the 7th argument (u2).
    # After 8 pushes (64 bytes) and subq $16 (16 bytes), total 80 bytes down.
    # So original stack arguments are at:
    # u2 is at [rsp+80]
    # v2 is at [rsp+88]
    # w  is at [rsp+96]
    # x  is at [rsp+104]
    # y  is at [rsp+112]
    # z  is at [rsp+120]

    movq    %rdi, %rbp        # n
    movq    %rcx, %rbx        # A
    movq    %r8,  %r12        # u1
    movq    %r9,  %r13        # v1

    # Load stack arguments
    movq    80(%rsp),   %r14   # u2
    movq    88(%rsp),   %r15   # v2
    movq    96(%rsp),   %r10   # w
    movq    104(%rsp),  %r11   # x
    movq    112(%rsp),  %r8    # y (reuse r8, u1 already saved to r12)
    movq    120(%rsp),  %r9    # z (reuse r9, v1 already saved to r13)

    # In System V AMD64 ABI, floating point args go in XMM registers
    # alpha is in %xmm0, beta is in %xmm1
    movapd  %xmm0, %xmm4      # save alpha
    movapd  %xmm1, %xmm5      # save beta

    cmpq    $0, %rbp
    je      .Lend

    # ============================================
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================
    xorl    %eax, %eax        # i = 0
.Lphase1_i:
    cmpq    %rbp, %rax
    jge     .Lphase2

    # Load and broadcast u1[i] and u2[i]
    vbroadcastsd  (%r12,%rax,8), %ymm2
    vbroadcastsd  (%r14,%rax,8), %ymm3

    # Row pointer for A: A + i*n*8
    movq    %rax, %rcx
    imulq   %rbp, %rcx
    leaq    (%rbx,%rcx,8), %rcx   # rcx = A + i*n*8

    xorl    %edx, %edx            # j = 0
.Lphase1_j:
    cmpq    %rbp, %rdx
    jge     .Lphase1_next_i

    # Check if we have at least 8 elements remaining
    movq    %rbp, %r11
    subq    %rdx, %r11
    cmpq    $8, %r11
    jl      .Lphase1_scalar

    vmovupd (%r13,%rdx,8), %ymm6   # v1[j..j+7]
    vmovupd (%r15,%rdx,8), %ymm7   # v2[j..j+7]

    vmulpd  %ymm6, %ymm2, %ymm8   # u1[i] * v1[j..]
    vmulpd  %ymm7, %ymm3, %ymm9   # u2[i] * v2[j..]
    vaddpd  %ymm8, %ymm9, %ymm9   # sum

    vmovupd (%rcx,%rdx,8), %ymm10 # A[i][j..j+7]
    vaddpd  %ymm9, %ymm10, %ymm10
    vmovupd %ymm10, (%rcx,%rdx,8)

    addq    $8, %rdx
    jmp     .Lphase1_j

.Lphase1_scalar:
    # Handle remaining elements scalar
    cmpq    %rbp, %rdx
    jge     .Lphase1_next_i

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    # xmm2 has u1[i] broadcast, xmm3 has u2[i] broadcast
    # We need to extract the low 64 bits of the broadcast value
    movsd   (%r13,%rdx,8), %xmm0
    # u1[i] is in the low 64 bits of xmm2 (vbroadcastsd puts it in all lanes)
    mulsd   %xmm2, %xmm0          # u1[i] * v1[j]
    movsd   (%r15,%rdx,8), %xmm1
    mulsd   %xmm3, %xmm1          # u2[i] * v2[j]
    addsd   %xmm1, %xmm0          # sum

    # Add to A[i][j]
    movsd   (%rcx,%rdx,8), %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%rcx,%rdx,8)

    addq    $1, %rdx
    jmp     .Lphase1_j

.Lphase1_next_i:
    addq    $1, %rax
    jmp     .Lphase1_i

    # ============================================
    # Phase 2: x[i] += beta * sum_j A[j][i]*y[j]
    # ============================================
    # For each i, compute dot product of column i of A with y
.Lphase2:
    xorl    %eax, %eax            # i = 0
.Lphase2_i:
    cmpq    %rbp, %rax
    jge     .Lphase3

    xorpd   %xmm0, %xmm0          # accumulator s = 0
    xorl    %ecx, %ecx            # j = 0
.Lphase2_j:
    cmpq    %rbp, %rcx
    jge     .Lphase2_dot_done

    # A[j*n + i] = A_base + j*n*8 + i*8
    movq    %rcx, %rdx
    imulq   %rbp, %rdx
    leaq    (%rbx,%rdx,8), %rdx
    addq    %rax, %rdx             # rdx = A + j*n*8 + i*8

    movsd   (%rdx), %xmm1
    mulsd   (%r8,%rcx,8), %xmm1   # * y[j]
    addsd   %xmm1, %xmm0

    addq    $1, %rcx
    jmp     .Lphase2_j

.Lphase2_dot_done:
    # x[i] += beta * s
    mulsd   %xmm5, %xmm0          # beta * s
    movsd   (%r11,%rax,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r11,%rax,8)  # x[i] += ...

    addq    $1, %rax
    jmp     .Lphase2_i

    # ============================================
    # Phase 3: x[i] += z[i]
    # ============================================
.Lphase3:
    xorl    %eax, %eax
.Lphase3_loop:
    cmpq    %rbp, %rax
    jge     .Lphase4

    movsd   (%r9,%rax,8), %xmm0
    movsd   (%r11,%rax,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r11,%rax,8)   # x[i] += z[i]
    addq    $1, %rax
    jmp     .Lphase3_loop

    # ============================================
    # Phase 4: w[i] += alpha * sum_j A[i][j]*x[j]
    # ============================================
.Lphase4:
    xorl    %eax, %eax            # i = 0
.Lphase4_i:
    cmpq    %rbp, %rax
    jge     .Lend

    xorpd   %xmm0, %xmm0          # accumulator s = 0
    xorl    %ecx, %ecx            # j = 0

    # Row pointer: A + i*n*8
    movq    %rax, %rdx
    imulq   %rbp, %rdx
    leaq    (%rbx,%rdx,8), %rdx

.Lphase4_j:
    cmpq    %rbp, %rcx
    jge     .Lphase4_dot_done

    movsd   (%rdx,%rcx,8), %xmm1   # A[i][j]
    mulsd   (%r11,%rcx,8), %xmm1  # * x[j]
    addsd   %xmm1, %xmm0

    addq    $1, %rcx
    jmp     .Lphase4_j

.Lphase4_dot_done:
    mulsd   %xmm4, %xmm0          # alpha * s
    movsd   (%r10,%rax,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10,%rax,8)  # w[i] += ...

    addq    $1, %rax
    jmp     .Lphase4_i

.Lend:
    addq    $16, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size gemver, .-gemver
