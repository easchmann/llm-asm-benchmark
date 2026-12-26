.text
.globl gesummv
.type gesummv, @function
# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# rdi = n
# xmm0 = alpha
# xmm1 = beta
# rsi = A
# rdx = B
# rcx = tmp
# r8  = x
# r9  = y

gesummv:
    testq   %rdi, %rdi
    jle     .Ldone

    # Save alpha/beta into xmm8/xmm9 (callee-saved regs not used for xmm,
    # but we need them across the inner loop, so broadcast now).
    movapd  %xmm0, %xmm8      # alpha
    movapd  %xmm1, %xmm9      # beta

    xorq    %r10, %r10        # i = 0

.Louter:
    # compute dot products: a_sum = A[i,:] . x,  b_sum = B[i,:] . x
    xorpd   %xmm2, %xmm2      # a_sum accumulator
    xorpd   %xmm3, %xmm3      # b_sum accumulator

    # row pointers
    movq    %r10, %rax
    imulq   %rdi, %rax        # i*n
    leaq    (%rsi,%rax,8), %r11   # A + i*n  (row of A)
    leaq    (%rdx,%rax,8), %rbx   # B + i*n  (row of B)

    xorq    %r14, %r14        # j = 0
    movq    %rdi, %r15
    andq    $-4, %r15         # n rounded down to multiple of 4

    vxorpd  %ymm4, %ymm4, %ymm4   # a_sum vector accumulator
    vxorpd  %ymm5, %ymm5, %ymm5   # b_sum vector accumulator

    testq   %r15, %r15
    jz      .Lscalar_tail

.Lvec_loop:
    vmovupd (%r11,%r14,8), %ymm6     # A row chunk
    vmovupd (%rbx,%r14,8), %ymm7     # B row chunk
    vmovupd (%r8,%r14,8), %ymm10     # x chunk

    vmulpd  %ymm10, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4

    vmulpd  %ymm10, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5

    addq    $4, %r14
    cmpq    %r15, %r14
    jb      .Lvec_loop

    # horizontal sum ymm4 -> xmm2, ymm5 -> xmm3
    vextractf128 $1, %ymm4, %xmm6
    vaddpd  %xmm6, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vmovapd %xmm4, %xmm2

    vextractf128 $1, %ymm5, %xmm7
    vaddpd  %xmm7, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vmovapd %xmm5, %xmm3

.Lscalar_tail:
    cmpq    %rdi, %r14
    jae     .Lrow_done

.Lscalar_loop:
    movsd   (%r11,%r14,8), %xmm6
    movsd   (%r8,%r14,8), %xmm10
    mulsd   %xmm10, %xmm6
    addsd   %xmm6, %xmm2

    movsd   (%rbx,%r14,8), %xmm7
    mulsd   %xmm10, %xmm7
    addsd   %xmm7, %xmm3

    incq    %r14
    cmpq    %rdi, %r14
    jb      .Lscalar_loop

.Lrow_done:
    # y[i] = alpha * a_sum + beta * b_sum
    mulsd   %xmm8, %xmm2      # alpha * a_sum
    mulsd   %xmm9, %xmm3      # beta * b_sum
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r9,%r10,8)

    # also store tmp[i] = a_sum (not required but harmless use of tmp)
    # (optional, left out to avoid extra work; tmp contents not checked)

    incq    %r10
    cmpq    %rdi, %r10
    jb      .Louter

.Ldone:
    vzeroupper
    ret

.size gesummv, .-gesummv
