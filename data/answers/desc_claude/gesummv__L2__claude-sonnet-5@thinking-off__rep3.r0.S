    .text
    .globl gesummv
    .type gesummv, @function

# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# Args (SysV):
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y
#
# Computes per row i:
#   s0 = sum_j A[i,j]*x[j]
#   s1 = sum_j B[i,j]*x[j]
#   tmp[i] = s0
#   y[i] = alpha*s0 + beta*s1

gesummv:
    testq   %rdi, %rdi
    jle     .Ldone

    # Save alpha, beta into xmm-preserved registers via stack (we need them per row)
    # Keep alpha in xmm8, beta in xmm9 (callee-saved not required for xmm, but
    # these are caller-saved; just keep them in registers we don't clobber).
    movsd   %xmm0, %xmm8
    movsd   %xmm1, %xmm9

    movq    %rdi, %r10      # n
    movq    %rsi, %r11      # A
    movq    %rdx, %r12      # B
    movq    %rcx, %r13      # tmp
    movq    %r8,  %r14      # x
    movq    %r9,  %r15      # y

    xorq    %rbx, %rbx      # i = 0

.Lrow_loop:
    cmpq    %r10, %rbx
    jge     .Ldone

    # row pointers
    movq    %rbx, %rax
    imulq   %r10, %rax      # i*n
    leaq    (%r11,%rax,8), %rcx   # A row ptr
    leaq    (%r12,%rax,8), %rdx   # B row ptr
    movq    %r14, %rsi            # x ptr (reset)

    vxorpd  %ymm0, %ymm0, %ymm0   # acc0 for A*x (4 doubles)
    vxorpd  %ymm1, %ymm1, %ymm1   # acc1 for B*x

    xorq    %rdi, %rdi      # j = 0
    movq    %r10, %r8       # n
    movq    %r8, %r9
    andq    $-4, %r9        # n rounded down to multiple of 4

.Lcol_loop4:
    cmpq    %r9, %rdi
    jge     .Lcol_tail_setup

    vmovupd (%rcx,%rdi,8), %ymm2    # A[i, j:j+4]
    vmovupd (%rdx,%rdi,8), %ymm3    # B[i, j:j+4]
    vmovupd (%rsi,%rdi,8), %ymm4    # x[j:j+4]

    vmulpd  %ymm2, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    vmulpd  %ymm3, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1

    addq    $4, %rdi
    jmp     .Lcol_loop4

.Lcol_tail_setup:
    # horizontal sum of ymm0 -> xmm0 (scalar s0)
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0      # s0 in low double of xmm0

    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1      # s1 in low double of xmm1

.Lcol_tail:
    cmpq    %r8, %rdi
    jge     .Lrow_done

    movsd   (%rcx,%rdi,8), %xmm2
    movsd   (%rsi,%rdi,8), %xmm4
    mulsd   %xmm4, %xmm2
    addsd   %xmm2, %xmm0

    movsd   (%rdx,%rdi,8), %xmm3
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm1

    incq    %rdi
    jmp     .Lcol_tail

.Lrow_done:
    # tmp[i] = s0  (xmm0)
    movsd   %xmm0, (%r13,%rbx,8)

    # y[i] = alpha*s0 + beta*s1
    mulsd   %xmm8, %xmm0
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r15,%rbx,8)

    incq    %rbx
    jmp     .Lrow_loop

.Ldone:
    ret

    .size gesummv, .-gesummv
