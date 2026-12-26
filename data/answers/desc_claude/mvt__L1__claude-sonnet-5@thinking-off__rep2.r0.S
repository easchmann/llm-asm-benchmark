# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# Arguments (SysV AMD64):
#   rdi = n
#   rsi = x1
#   rdx = x2
#   rcx = y_1
#   r8  = y_2
#   r9  = A
#
# First loop:  x1[i] += sum_j A[i*n+j] * y_1[j]
# Second loop: x2[i] += sum_j A[j*n+i] * y_2[j]

    .text
    .globl mvt
    .type mvt, @function

mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    # Save args into stable registers
    movq    %rdi, %rbp        # n
    movq    %rsi, %r12        # x1
    movq    %rdx, %r13        # x2
    movq    %rcx, %r14        # y_1
    movq    %r8,  %r15        # y_2
    movq    %r9,  %rbx        # A

    # ---------- First loop: x1[i] += sum_j A[i*n+j]*y_1[j] ----------
    xorq    %r10, %r10        # i = 0
.Lrow_loop:
    cmpq    %rbp, %r10
    jge     .Lrow_done

    movq    %r10, %rax
    imulq   %rbp, %rax        # i*n
    leaq    (%rbx,%rax,8), %r9  # pointer to A[i*n+0]

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx        # j = 0

    movq    %rbp, %r8
    andq    $-4, %r8          # n rounded down to multiple of 4

.Lrow_vec:
    cmpq    %r8, %rcx
    jge     .Lrow_tail_setup
    vmovupd (%r9,%rcx,8), %ymm1
    vmovupd (%r14,%rcx,8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $4, %rcx
    jmp     .Lrow_vec

.Lrow_tail_setup:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm0, %xmm0

.Lrow_tail:
    cmpq    %rbp, %rcx
    jge     .Lrow_store
    vmovsd  (%r9,%rcx,8), %xmm1
    vmovsd  (%r14,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lrow_tail

.Lrow_store:
    vmovsd  (%r12,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%r10,8)

    incq    %r10
    jmp     .Lrow_loop

.Lrow_done:
    # ---------- Second loop: x2[i] += sum_j A[j*n+i]*y_2[j] ----------
    xorq    %r10, %r10        # j = 0 (outer loop over rows of A)
.Lcol_outer:
    cmpq    %rbp, %r10
    jge     .Lcol_outer_done

    movq    %r10, %rax
    imulq   %rbp, %rax        # j*n
    leaq    (%rbx,%rax,8), %r9  # pointer to A[j*n+0]

    vmovsd  (%r15,%r10,8), %xmm0  # y_2[j] scalar
    vmovddup %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0  # broadcast y_2[j] into ymm0

    xorq    %rcx, %rcx
    movq    %rbp, %r8
    andq    $-4, %r8

.Lcol_vec:
    cmpq    %r8, %rcx
    jge     .Lcol_tail

    vmovupd (%r9,%rcx,8), %ymm2        # A[j*n + i..i+3]
    vmovupd (%r13,%rcx,8), %ymm3       # x2[i..i+3]
    vfmadd231pd %ymm0, %ymm2, %ymm3
    vmovupd %ymm3, (%r13,%rcx,8)

    addq    $4, %rcx
    jmp     .Lcol_vec

.Lcol_tail:
    cmpq    %rbp, %rcx
    jge     .Lcol_next
    vmovsd  (%r9,%rcx,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%r13,%rcx,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r13,%rcx,8)
    incq    %rcx
    jmp     .Lcol_tail

.Lcol_next:
    incq    %r10
    jmp     .Lcol_outer

.Lcol_outer_done:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Ldone:
    ret

    .size mvt, .-mvt
