    .text
    .globl gemver
    .p2align 4

# void gemver(long n, double alpha, double beta, double *A, const double *u1,
#             const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Entry:
#   rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
#   xmm0 = alpha, xmm1 = beta
#   Stack: [rsp]=w, [rsp+8]=x, [rsp+16]=y, [rsp+24]=z

gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # After 5 pushes, rsp is 40 below entry
    # w was at entry_rsp, now at rsp+40
    # x at rsp+48, y at rsp+56, z at rsp+64
    # Wait: entry rsp pointed to w. After 5 pushes, rsp decreased by 40.
    # So w is at rsp+40, x at rsp+48, y at rsp+56, z at rsp+64.
    movq    40(%rsp), %r10        # r10 = w
    movq    48(%rsp), %r11        # r11 = x
    movq    56(%rsp), %rbx        # rbx = y
    movq    64(%rsp), %r12        # r12 = z
    movq    %rdi, %r15            # r15 = n
    movsd   %xmm0, 72(%rsp)      # save alpha
    movsd   %xmm1, 80(%rsp)      # save beta

    # ========================================================================
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ========================================================================
    movq    %rsi, %r13            # r13 = A row pointer
    xorq    %r14, %r14            # r14 = i

.Lstep1_loop:
    cmpq    %r15, %r14
    jge     .Lstep1_done
    # Load u1[i], u2[i]
    movsd   8*(%rdx,%r14), %xmm2
    vbroadcastsd %xmm2, %ymm2
    movsd   8*(%r8,%r14), %xmm3
    vbroadcastsd %xmm3, %ymm3

    xorq    %rax, %rax            # j = 0
.Lstep1_inner:
    # Check if rax + 4 <= r15
    leaq    4(%rax), %r14         # TEMP (will restore r14)
    cmpq    %r15, %r14
    ja      .Lstep1_scalar
    vmovupd 8*(%r13,%rax), %ymm4
    vmovupd 8*(%rcx,%rax), %ymm5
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
    movsd   8*(%rcx,%rax), %xmm5
    movsd   8*(%r9,%rax), %xmm6
    mulsd   %xmm5, %xmm2          # u1[i]*v1[j]
    addsd   %xmm2, %xmm4
    mulsd   %xmm6, %xmm3          # u2[i]*v2[j]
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
    movsd   80(%rsp), %xmm1       # beta

.Lstep2_loop:
    cmpq    %r15, %r14
    jge     .Lstep2_done
    movsd   8*(%rbx,%r14), %xmm2  # y[r]
    mulsd   %xmm1, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xorq    %rax, %rax
.Lstep2_inner:
    leaq    4(%rax), %r14
    cmpq    %r15, %r14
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
    leaq    4(%rax), %r14
    cmpq    %r15, %r14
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
    movsd   72(%rsp), %xmm1       # alpha

.Lstep4_loop:
    cmpq    %r15, %r14
    jge     .Lstep4_done
    vpxor   %ymm0, %ymm0

    xorq    %rax, %rax
.Lstep4_dot:
    leaq    4(%rax), %r14
    cmpq    %r15, %r14
    ja      .Lstep4_scalar
    vmovupd 8*(%r13,%rax), %ymm2
    vmovupd 8*(%r11,%rax), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Lstep4_dot

.Lstep4_scalar:
    cmpq    %r15, %rax
    jge     .Lstep4_reduce
    movsd   8*(%r13,%rax), %xmm2
    movsd   8*(%r11,%rax), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    addq    $1, %rax
    jmp     .Lstep4_scalar

.Lstep4_reduce:
    vextractf128 $1, %ymm0, %xmm2
    movapd  %xmm0, %xmm3
    unpckhpd %xmm3, %xmm3
    addsd   %xmm3, %xmm0          # xmm0 = [a0+a1, ...]
    unpckhpd %xmm2, %xmm2
    addsd   %xmm2, %xmm2          # xmm2 = [a2+a3, ...]
    addpd   %xmm2, %xmm0          # xmm0 = [a0+a1+a2+a3, ...]
    movsd   %xmm0, %xmm0          # ensure clean
    movsd   8*(%r10,%r14), %xmm4
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm4
    movsd   %xmm4, 8*(%r10,%r14)

    leaq    8*(%r13,%r15), %r13
    incq    %r14
    jmp     .Lstep4_loop
.Lstep4_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
