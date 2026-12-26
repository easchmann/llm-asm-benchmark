# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# Arguments (SysV AMD64):
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y
#
# Algorithm:
#   for i in 0..n-1:
#     s = 0
#     t = 0
#     for j in 0..n-1:
#       s += A[i*n+j] * x[j]
#       t += B[i*n+j] * x[j]
#     tmp[i] = s
#     y[i] = alpha*s + beta*t

    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    testq   %rdi, %rdi
    jle     .Ldone

    # save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # save alpha, beta into stack slots
    subq    $32, %rsp
    movsd   %xmm0, 0(%rsp)      # alpha
    movsd   %xmm1, 8(%rsp)      # beta

    # Save needed args into callee-saved registers
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    movq    %rdi, %r10          # n -> r10
    movq    %rsi, %r11          # A -> r11
    movq    %rdx, %r12          # B -> r12
    movq    %rcx, %r13          # tmp -> r13
    movq    %r8,  %r14          # x -> r14
    movq    %r9,  %r15          # y -> r15

    xorq    %rbx, %rbx          # i = 0  (row index)

.Lrow_loop:
    cmpq    %r10, %rbx
    jge     .Lend_rows

    # row base pointers: A + i*n*8, B + i*n*8
    movq    %rbx, %rax
    imulq   %r10, %rax          # i*n
    leaq    (%r11,%rax,8), %rsi # rowA = A + i*n*8
    leaq    (%r12,%rax,8), %rdx # rowB = B + i*n*8

    xorpd   %xmm2, %xmm2        # s = 0 (sum for A row)
    xorpd   %xmm3, %xmm3        # t = 0 (sum for B row)

    xorq    %rcx, %rcx          # j = 0
    movq    %r10, %r8           # n
    movq    %r8, %r9
    andq    $-4, %r9            # n rounded down to multiple of 4

    cmpq    $4, %r8
    jl      .Lscalar_tail_init

    # vectorized accumulation using AVX (ymm) 4 doubles at a time
    vxorpd  %ymm4, %ymm4, %ymm4  # acc for A
    vxorpd  %ymm5, %ymm5, %ymm5  # acc for B

.Lvec_loop:
    cmpq    %r9, %rcx
    jge     .Lvec_done

    vmovupd (%rsi,%rcx,8), %ymm6      # A[i, j..j+3]
    vmovupd (%rdx,%rcx,8), %ymm7      # B[i, j..j+3]
    vmovupd (%r14,%rcx,8), %ymm8      # x[j..j+3]

    vmulpd  %ymm8, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4

    vmulpd  %ymm8, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5

    addq    $4, %rcx
    jmp     .Lvec_loop

.Lvec_done:
    # horizontal sum of ymm4 into xmm2, ymm5 into xmm3
    vextractf128 $1, %ymm4, %xmm9
    vextractf128 $1, %ymm5, %xmm10
    vaddpd  %xmm9, %xmm4, %xmm4      # low 2 lanes combined with high 2 lanes
    vaddpd  %xmm10, %xmm5, %xmm5

    vhaddpd %xmm4, %xmm4, %xmm4
    vhaddpd %xmm5, %xmm5, %xmm5

    vmovapd %xmm4, %xmm2             # s = sum
    vmovapd %xmm5, %xmm3             # t = sum

    vzeroupper

.Lscalar_tail_init:
    # scalar tail loop from rcx (already partially advanced) to n
.Lscalar_loop:
    cmpq    %r8, %rcx
    jge     .Lrow_done

    movsd   (%rsi,%rcx,8), %xmm4     # A[i,j]
    movsd   (%rdx,%rcx,8), %xmm5     # B[i,j]
    movsd   (%r14,%rcx,8), %xmm6     # x[j]

    mulsd   %xmm6, %xmm4
    addsd   %xmm4, %xmm2             # s += A*x

    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm3             # t += B*x

    incq    %rcx
    jmp     .Lscalar_loop

.Lrow_done:
    # store tmp[i] = s
    movsd   %xmm2, (%r13,%rbx,8)

    # y[i] = alpha*s + beta*t
    movsd   0(%rsp), %xmm4           # alpha
    movsd   8(%rsp), %xmm5           # beta
    mulsd   %xmm2, %xmm4             # alpha*s
    mulsd   %xmm3, %xmm5             # beta*t
    addsd   %xmm5, %xmm4
    movsd   %xmm4, (%r15,%rbx,8)

    incq    %rbx
    jmp     .Lrow_loop

.Lend_rows:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
.Ldone:
    ret

    .size gesummv, .-gesummv
