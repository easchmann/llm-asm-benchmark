    .text
    .globl gemver
    .p2align 4

# void gemver(long n, double alpha, double beta, double *A, const double *u1,
#             const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Entry (System V):
#   rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
#   xmm0 = alpha, xmm1 = beta
#   Stack (from rsp): w at +8, x at +16, y at +24, z at +32

gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # After 7 pushes (56 bytes), the original stack arguments are at:
    # w:  56 + 8  = 64(%rsp)
    # x:  56 + 16 = 72(%rsp)
    # y:  56 + 24 = 80(%rsp)
    # z:  56 + 32 = 88(%rsp)
    movq    64(%rsp), %r10        # r10 = w
    movq    72(%rsp), %r11        # r11 = x
    movq    80(%rsp), %rbx        # rbx = y
    movq    88(%rsp), %r12        # r12 = z
    movq    %rdi, %r15            # r15 = n
    movsd   96(%rsp), %xmm0       # keep alpha (xmm0)
    movsd   104(%rsp), %xmm1      # keep beta (xmm1)
    # Save alpha and beta in callee-saved registers we control
    # Actually, let's just use xmm0 and xmm1 directly since we'll pop before return
    # But we need them preserved through the computation. Let's save to stack.
    movsd   %xmm0, 96(%rsp)       # save alpha
    movsd   %xmm1, 104(%rsp)      # save beta

    # ========================================================================
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ========================================================================
    movq    %rsi, %r13            # r13 = A row pointer
    xorq    %r14, %r14            # r14 = i

.Lstep1_loop:
    cmpq    %r15, %r14
    jge     .Lstep1_done

    # Load u1[i], u2[i] and broadcast
    movsd   8*(%rdx,%r14), %xmm2
    vbroadcastsd %xmm2, %ymm2
    movsd   8*(%r8,%r14), %xmm3
    vbroadcastsd %xmm3, %ymm3

    xorq    %rax, %rax            # j = 0
.Lstep1_inner:
    leaq    4(%rax), %rcx
    cmpq    %r15, %rcx
    ja      .Lstep1_scalar
    vmovupd 8*(%r13,%rax), %ymm4
    vmovupd 8*(%rdx,%rax), %ymm5
    vmovupd 8*(%r9,%rax), %ymm6
    vmulpd  %ymm2, %ymm5, %ymm5
    vmulpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, 8*(%r13,%rax)
    addq    $4, %rax
    jmp     .Lstep1_inner

.Lstep1_scalar:
    cmpq    %r15, %rax
    jge     .Lstep1_next_row
    movsd   8*(%r13,%rax), %xmm4
    movsd   8*(%rdx,%rax), %xmm5
    movsd   8*(%r9,%rax), %xmm6
    mulsd   %xmm5, %xmm2
    addsd   %xmm2, %xmm4
    mulsd   %xmm6, %xmm3
    addsd   %xmm3, %xmm4
    movsd   %xmm4, 8*(%r13,%rax)
    addq    $1, %rax
    jmp     .Lstep1_scalar

.Lstep1_next_row:
    leaq    8*(%r13,%r15), %r13
    incq    %r14
    jmp     .Lstep1_loop
.Lstep1_done:

    # ========================================================================
    # Step 2: x[i] += beta * sum_j A[j][i]*y[j]  =>  x += beta * A^T * y
    # ========================================================================
    movq    %rsi, %r13
    xorq    %r14, %r14
    movsd   104(%rsp), %xmm1      # beta

.Lstep2_loop:
    cmpq    %r15, %r14
    jge     .Lstep2_done

    # t = beta * y[r], broadcast to ymm2
    movsd   8*(%rbx,%r14), %xmm2
    mulsd   %xmm1, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xorq    %rax, %rax
.Lstep2_inner:
    leaq    4(%rax), %rcx
    cmpq    %r15, %rcx
    ja      .Lstep2_scalar
    vmovupd 8*(%r13,%rax), %ymm3
    vmovupd 8*(%r11,%rax), %ymm4
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, 8*(%r11,%rax)
    addq    $4, %rax
    jmp     .Lstep2_inner

.Lstep2_scalar:
    cmpq    %r15, %rax
    jge     .Lstep2_next_row
    movsd   8*(%r13,%rax), %xmm3
    movsd   8*(%r11,%rax), %xmm4
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm4
    movsd   %xmm4, 8*(%r11,%rax)
    addq    $1, %rax
    jmp     .Lstep2_scalar

.Lstep2_next_row:
    leaq    8*(%r13,%r15), %r13
    incq    %r14
    jmp     .Lstep2_loop
.Lstep2_done:

    # ========================================================================
    # Step 3: x[i] += z[i]
    # ========================================================================
    xorq    %rax, %rax
.Lstep3_inner:
    leaq    4(%rax), %rcx
    cmpq    %r15, %rcx
    ja      .Lstep3_scalar
    vmovupd 8*(%r11,%rax), %ymm4
    vmovupd 8*(%r12,%rax), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, 8*(%r11,%rax)
    addq    $4, %rax
    jmp     .Lstep3_inner

.Lstep3_scalar:
    cmpq    %r15, %rax
    jge     .Lstep3_done
    movsd   8*(%r11,%rax), %xmm4
    movsd   8*(%r12,%rax), %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, 8*(%r11,%rax)
    addq    $1, %rax
    jmp     .Lstep3_scalar
.Lstep3_done:

    # ========================================================================
    # Step 4: w[i] += alpha * sum_j A[i][j]*x[j]  =>  w += alpha * A * x
    # ========================================================================
    movq    %rsi, %r13
    xorq    %r14, %r14
    movsd   96(%rsp), %xmm0       # alpha

.Lstep4_loop:
    cmpq    %r15, %r14
    jge     .Lstep4_done

    # Accumulator ymm1 = 0
    vpxor   %ymm1, %ymm1, %ymm1

    xorq    %rax, %rax
.Lstep4_dot:
    leaq    4(%rax), %rcx
    cmpq    %r15, %rcx
    ja      .Lstep4_scalar
    vmovupd 8*(%r13,%rax), %ymm2
    vmovupd 8*(%r11,%rax), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $4, %rax
    jmp     .Lstep4_dot

.Lstep4_scalar:
    cmpq    %r15, %rax
    jge     .Lstep4_reduce
    movsd   8*(%r13,%rax), %xmm2
    movsd   8*(%r11,%rax), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    addq    $1, %rax
    jmp     .Lstep4_scalar

.Lstep4_reduce:
    # Reduce ymm1 (4 doubles) to a single scalar in xmm1
    vextractf128 $1, %ymm1, %xmm2
    # xmm1 = [a0, a1, ...], xmm2 = [a2, a3, ...]
    movapd  %xmm1, %xmm3
    unpckhpd %xmm3, %xmm3       # xmm3 = [a1, a1, ...]
    addsd   %xmm3, %xmm1        # xmm1 = [a0+a1, ...]
    unpckhpd %xmm2, %xmm2       # xmm2 = [a3, a3, ...]
    addsd   %xmm2, %xmm2        # xmm2 = [a2+a3, ...]
    addsd   %xmm2, %xmm1        # xmm1 = [a0+a1+a2+a3, ...]
    # Now xmm1[0] has the total

    # w[i] += alpha * sum
    movsd   8*(%r10,%r14), %xmm4
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm4
    movsd   %xmm4, 8*(%r10,%r14)

    leaq    8*(%r13,%r15), %r13
    incq    %r14
    jmp     .Lstep4_loop
.Lstep4_done:

    vzeroupper
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
