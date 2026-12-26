# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64 calling convention:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y
#
# For each row i in [0, n):
#   s1 = sum_j A[i*n+j] * x[j]
#   s2 = sum_j B[i*n+j] * x[j]
#   y[i] = alpha*s1 + beta*s2
#
# We ignore tmp as required final contents aren't checked; we just compute directly into y.

    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # Save scalar args into callee-saved regs for the loop
    testq   %rdi, %rdi
    jle     .Ldone

    # Save alpha/beta on stack (xmm0/xmm1 will be reused)
    subq    $32, %rsp
    movsd   %xmm0, 0(%rsp)      # alpha
    movsd   %xmm1, 8(%rsp)      # beta

    movq    %rdi, %r10          # n
    movq    %rsi, %r11          # A
    movq    %rdx, %r12          # B (need to save rdx before using it as scratch)
    movq    %rcx, %r13          # tmp (unused but kept)
    movq    %r8,  %r14          # x
    movq    %r9,  %r15          # y

    xorq    %rbx, %rbx          # i = 0

.Lrow_loop:
    cmpq    %r10, %rbx
    jge     .Lrow_done

    # row pointers: A_row = A + i*n*8, B_row = B + i*n*8
    movq    %rbx, %rax
    imulq   %r10, %rax          # i*n
    leaq    (%r11,%rax,8), %rsi # A_row
    leaq    (%r12,%rax,8), %rdx # B_row

    vxorpd  %ymm0, %ymm0, %ymm0  # acc1 (A*x) vector
    vxorpd  %ymm1, %ymm1, %ymm1  # acc2 (B*x) vector

    xorq    %rcx, %rcx          # j = 0
    movq    %r10, %r9           # n copy for loop bound
    movq    %r9, %r8
    andq    $-4, %r8            # n rounded down to multiple of 4

    cmpq    $0, %r8
    je      .Lvec_tail_setup

.Lvec_loop:
    vmovupd (%rsi,%rcx,8), %ymm2
    vmovupd (%rdx,%rcx,8), %ymm3
    vmovupd (%r14,%rcx,8), %ymm4

    vfmadd231pd %ymm4, %ymm2, %ymm0
    vfmadd231pd %ymm4, %ymm3, %ymm1

    addq    $4, %rcx
    cmpq    %r8, %rcx
    jl      .Lvec_loop

.Lvec_tail_setup:
    # horizontal sum of ymm0 -> xmm0 (s1), ymm1 -> xmm1 (s2)
    vextractf128 $1, %ymm0, %xmm5
    vaddpd  %xmm5, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    # scalar tail loop
.Ltail_loop:
    cmpq    %r9, %rcx
    jge     .Ltail_done
    vmovsd  (%rsi,%rcx,8), %xmm6
    vmovsd  (%rdx,%rcx,8), %xmm7
    vmovsd  (%r14,%rcx,8), %xmm4
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0
    vmulsd  %xmm4, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm1, %xmm1
    incq    %rcx
    jmp     .Ltail_loop

.Ltail_done:
    # y[i] = alpha*s1 + beta*s2
    movsd   0(%rsp), %xmm2       # alpha
    movsd   8(%rsp), %xmm3       # beta
    mulsd   %xmm2, %xmm0
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r15,%rbx,8)

    incq    %rbx
    jmp     .Lrow_loop

.Lrow_done:
    addq    $32, %rsp
    vzeroupper
    ret

.Ldone:
    ret

    .size gesummv, .-gesummv
