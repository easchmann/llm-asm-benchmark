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
# For each row i:
#   tmp[i] = sum_j A[i*n+j] * x[j]
#   y[i]   = sum_j B[i*n+j] * x[j]
#   y[i]   = alpha*tmp[i] + beta*y[i]

.text
.globl gesummv
.type gesummv,@function
gesummv:
    testq   %rdi, %rdi
    jle     .Lret

    # Preserve callee-saved regs we use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move pointer args to safe regs not needed for scalars
    movq    %rsi, %r14      # r14 = A
    movq    %rdx, %r15      # r15 = B
    movq    %rcx, %rbx      # rbx = tmp
    movq    %r8,  %r12      # r12 = x
    movq    %r9,  %r13      # r13 = y
    movq    %rdi, %r10      # r10 = n

    xorq    %r11, %r11      # r11 = i

.Lrow_loop:
    cmpq    %r10, %r11
    jge     .Ldone

    movq    %r11, %rax
    imulq   %r10, %rax         # rax = i*n
    leaq    (%r14,%rax,8), %rsi  # rsi = &A[i*n]  (row pointer for A)
    leaq    (%r15,%rax,8), %rdx  # rdx = &B[i*n]  (row pointer for B)

    vxorpd  %xmm2, %xmm2, %xmm2   # sumA scalar accumulator (low 64 bits)
    vxorpd  %xmm3, %xmm3, %xmm3   # sumB scalar accumulator (low 64 bits)
    vxorpd  %xmm8, %xmm8, %xmm8   # vector accum A (4 doubles)
    vxorpd  %xmm9, %xmm9, %xmm9   # vector accum B (4 doubles)

    xorq    %rcx, %rcx            # j = 0
    movq    %r10, %r8             # r8 = n (copy, since original r8/x moved to r12)
    movq    %r8, %rax
    andq    $-4, %rax             # rax = n rounded down to multiple of 4

.Lcol_vec:
    cmpq    %rax, %rcx
    jge     .Lcol_tail

    vmovupd (%rsi,%rcx,8), %ymm4     # A row chunk
    vmovupd (%rdx,%rcx,8), %ymm5     # B row chunk
    vmovupd (%r12,%rcx,8), %ymm6     # x chunk

    vmulpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm8, %ymm8

    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm9, %ymm9

    addq    $4, %rcx
    jmp     .Lcol_vec

.Lcol_tail:
    # horizontal reduce ymm8 -> xmm2, ymm9 -> xmm3
    vextractf128 $1, %ymm8, %xmm10
    vaddpd  %xmm10, %xmm8, %xmm8
    vhaddpd %xmm8, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm2, %xmm2

    vextractf128 $1, %ymm9, %xmm10
    vaddpd  %xmm10, %xmm9, %xmm9
    vhaddpd %xmm9, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm3, %xmm3

.Lcol_scalar:
    cmpq    %r8, %rcx
    jge     .Lcol_done

    vmovsd  (%rsi,%rcx,8), %xmm4
    vmovsd  (%r12,%rcx,8), %xmm6
    vmulsd  %xmm6, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    vmovsd  (%rdx,%rcx,8), %xmm5
    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    incq    %rcx
    jmp     .Lcol_scalar

.Lcol_done:
    # tmp[i] = sumA ; result = alpha*sumA + beta*sumB
    vmovsd  %xmm2, (%rbx,%r11,8)

    vmulsd  %xmm0, %xmm2, %xmm4    # alpha * sumA
    vmulsd  %xmm1, %xmm3, %xmm5    # beta  * sumB
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%r11,8)

    incq    %r11
    jmp     .Lrow_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
.Lret:
    ret
.size gesummv, .-gesummv
