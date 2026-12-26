.text
.globl gemver
.type gemver,@function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Incoming registers:
# rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
# stack (before prologue): [rsp+8]=w [rsp+16]=x [rsp+24]=y [rsp+32]=z

gemver:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # 6 pushes = 48 bytes; original stack args now at +48
    movq    56(%rsp), %r10     # w
    movq    64(%rsp), %r11     # x
    movq    72(%rsp), %r12     # y
    movq    80(%rsp), %r13     # z

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %r14         # n
    movq    %rsi, %r15         # A
    movq    %rdx, %rbx         # u1
    movq    %rcx, %rbp         # v1
    # u2 stays in r8, v2 stays in r9

    subq    $32, %rsp
    movsd   %xmm0, 0(%rsp)     # alpha
    movsd   %xmm1, 8(%rsp)     # beta

    # =========================================================
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # =========================================================
    xorq    %rcx, %rcx
.Ls1_i_loop:
    cmpq    %r14, %rcx
    jge     .Ls1_done

    movsd   (%rbx,%rcx,8), %xmm2
    unpcklpd %xmm2, %xmm2
    movsd   (%r8,%rcx,8), %xmm3
    unpcklpd %xmm3, %xmm3

    movq    %rcx, %rax
    imulq   %r14, %rax
    leaq    (%r15,%rax,8), %rsi

    xorq    %rdx, %rdx
.Ls1_j_vec:
    movq    %r14, %rax
    subq    %rdx, %rax
    cmpq    $4, %rax
    jl      .Ls1_j_tail

    movupd  (%rbp,%rdx,8), %xmm4
    movupd  16(%rbp,%rdx,8), %xmm5
    mulpd   %xmm2, %xmm4
    mulpd   %xmm2, %xmm5

    movupd  (%r9,%rdx,8), %xmm6
    movupd  16(%r9,%rdx,8), %xmm7
    mulpd   %xmm3, %xmm6
    mulpd   %xmm3, %xmm7

    addpd   %xmm6, %xmm4
    addpd   %xmm7, %xmm5

    movupd  (%rsi,%rdx,8), %xmm8
    movupd  16(%rsi,%rdx,8), %xmm9
    addpd   %xmm4, %xmm8
    addpd   %xmm5, %xmm9
    movupd  %xmm8, (%rsi,%rdx,8)
    movupd  %xmm9, 16(%rsi,%rdx,8)

    addq    $4, %rdx
    jmp     .Ls1_j_vec

.Ls1_j_tail:
    cmpq    %r14, %rdx
    jge     .Ls1_i_next

    movsd   (%rbp,%rdx,8), %xmm4
    mulsd   %xmm2, %xmm4
    movsd   (%r9,%rdx,8), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm4
    movsd   (%rsi,%rdx,8), %xmm8
    addsd   %xmm4, %xmm8
    movsd   %xmm8, (%rsi,%rdx,8)

    incq    %rdx
    jmp     .Ls1_j_tail

.Ls1_i_next:
    incq    %rcx
    jmp     .Ls1_i_loop
.Ls1_done:

    # =========================================================
    # Step 2a: x[i] += beta * sum_j A[j][i]*y[j]
    # =========================================================
    movsd   8(%rsp), %xmm1
    unpcklpd %xmm1, %xmm1

    xorq    %rdx, %rdx
.Ls2_j_loop:
    cmpq    %r14, %rdx
    jge     .Ls2_done

    movq    %rdx, %rax
    imulq   %r14, %rax
    leaq    (%r15,%rax,8), %rsi

    movsd   (%r12,%rdx,8), %xmm2
    unpcklpd %xmm2, %xmm2
    mulpd   %xmm1, %xmm2

    xorq    %rcx, %rcx
.Ls2_i_vec:
    movq    %r14, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .Ls2_i_tail

    movupd  (%rsi,%rcx,8), %xmm3
    movupd  16(%rsi,%rcx,8), %xmm4
    mulpd   %xmm2, %xmm3
    mulpd   %xmm2, %xmm4

    movupd  (%r11,%rcx,8), %xmm5
    movupd  16(%r11,%rcx,8), %xmm6
    addpd   %xmm3, %xmm5
    addpd   %xmm4, %xmm6
    movupd  %xmm5, (%r11,%rcx,8)
    movupd  %xmm6, 16(%r11,%rcx,8)

    addq    $4, %rcx
    jmp     .Ls2_i_vec

.Ls2_i_tail:
    cmpq    %r14, %rcx
    jge     .Ls2_i_next

    movsd   (%rsi,%rcx,8), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   (%r11,%rcx,8), %xmm5
    addsd   %xmm3, %xmm5
    movsd   %xmm5, (%r11,%rcx,8)

    incq    %rcx
    jmp     .Ls2_i_tail

.Ls2_i_next:
    incq    %rdx
    jmp     .Ls2_j_loop
.Ls2_done:

    # Step 2b: x[i] += z[i]
    xorq    %rcx, %rcx
.Ls2z_vec:
    movq    %r14, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .Ls2z_tail

    movupd  (%r11,%rcx,8), %xmm3
    movupd  16(%r11,%rcx,8), %xmm4
    movupd  (%r13,%rcx,8), %xmm5
    movupd  16(%r13,%rcx,8), %xmm6
    addpd   %xmm5, %xmm3
    addpd   %xmm6, %xmm4
    movupd  %xmm3, (%r11,%rcx,8)
    movupd  %xmm4, 16(%r11,%rcx,8)

    addq    $4, %rcx
    jmp     .Ls2z_vec

.Ls2z_tail:
    cmpq    %r14, %rcx
    jge     .Ls3_start

    movsd   (%r11,%rcx,8), %xmm3
    movsd   (%r13,%rcx,8), %xmm5
    addsd   %xmm5, %xmm3
    movsd   %xmm3, (%r11,%rcx,8)

    incq    %rcx
    jmp     .Ls2z_tail

    # =========================================================
    # Step 3: w[i] += alpha * sum_j A[i][j]*x[j]
    # =========================================================
.Ls3_start:
    xorq    %rcx, %rcx
.Ls3_i_loop:
    cmpq    %r14, %rcx
    jge     .Ls3_done

    movq    %rcx, %rax
    imulq   %r14, %rax
    leaq    (%r15,%rax,8), %rsi

    xorpd   %xmm8, %xmm8
    xorpd   %xmm9, %xmm9

    xorq    %rdx, %rdx
.Ls3_j_vec:
    movq    %r14, %rax
    subq    %rdx, %rax
    cmpq    $4, %rax
    jl      .Ls3_j_sum

    movupd  (%rsi,%rdx,8), %xmm2
    movupd  16(%rsi,%rdx,8), %xmm3
    movupd  (%r11,%rdx,8), %xmm4
    movupd  16(%r11,%rdx,8), %xmm5
    mulpd   %xmm4, %xmm2
    mulpd   %xmm5, %xmm3
    addpd   %xmm2, %xmm8
    addpd   %xmm3, %xmm9

    addq    $4, %rdx
    jmp     .Ls3_j_vec

.Ls3_j_sum:
    addpd   %xmm9, %xmm8
    haddpd  %xmm8, %xmm8        # xmm8 low = sum of vectorized part

.Ls3_j_tail:
    cmpq    %r14, %rdx
    jge     .Ls3_scalar_done

    movsd   (%rsi,%rdx,8), %xmm2
    movsd   (%r11,%rdx,8), %xmm4
    mulsd   %xmm4, %xmm2
    addsd   %xmm2, %xmm8

    incq    %rdx
    jmp     .Ls3_j_tail

.Ls3_scalar_done:
    movsd   0(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    movsd   (%r10,%rcx,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10,%rcx,8)

    incq    %rcx
    jmp     .Ls3_i_loop

.Ls3_done:
    addq    $32, %rsp
.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size gemver, .-gemver
