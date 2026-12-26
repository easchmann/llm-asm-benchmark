.globl gesummv
.text
.type gesummv, @function

# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# Arguments (SysV):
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

    pushq   %rbx
    pushq   %r12

    # Save alpha/beta scalars to stack since we need xmm0/xmm1 throughout
    subq    $32, %rsp
    movsd   %xmm0, 0(%rsp)   # alpha
    movsd   %xmm1, 8(%rsp)   # beta

    xorq    %r10, %r10       # i = 0

.Lrow_loop:
    # row pointers
    movq    %r10, %rax
    imulq   %rdi, %rax       # i*n
    leaq    (%rsi,%rax,8), %r11   # A row pointer
    leaq    (%rdx,%rax,8), %rbx   # B row pointer

    xorpd   %xmm2, %xmm2     # acc for A (tmp[i])
    xorpd   %xmm3, %xmm3     # acc for B (y[i])

    xorq    %rax, %rax       # j = 0
    movq    %rdi, %r12
    andq    $-4, %r12        # n rounded down to multiple of 4

    cmpq    $4, %rdi
    jl      .Lscalar_loop

    vxorpd  %ymm4, %ymm4, %ymm4   # accumulator A (vector)
    vxorpd  %ymm5, %ymm5, %ymm5   # accumulator B (vector)

.Lvec_loop:
    vmovupd (%r11,%rax,8), %ymm6
    vmovupd (%rbx,%rax,8), %ymm7
    vmovupd (%r8,%rax,8), %ymm8

    vmulpd  %ymm6, %ymm8, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4

    vmulpd  %ymm7, %ymm8, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5

    addq    $4, %rax
    cmpq    %r12, %rax
    jl      .Lvec_loop

    # horizontal sum ymm4 -> xmm2, ymm5 -> xmm3
    vextractf128 $1, %ymm4, %xmm9
    vaddpd  %xmm9, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vmovapd %xmm4, %xmm2

    vextractf128 $1, %ymm5, %xmm9
    vaddpd  %xmm9, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vmovapd %xmm5, %xmm3

    vzeroupper

.Lscalar_loop:
    cmpq    %rdi, %rax
    jge     .Lrow_done

    movsd   (%r11,%rax,8), %xmm6
    movsd   (%r8,%rax,8), %xmm8
    mulsd   %xmm8, %xmm6
    addsd   %xmm6, %xmm2

    movsd   (%rbx,%rax,8), %xmm7
    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm3

    incq    %rax
    jmp     .Lscalar_loop

.Lrow_done:
    # store tmp[i]
    movsd   %xmm2, (%rcx,%r10,8)

    # y[i] = alpha * tmp[i] + beta * y_local
    movsd   0(%rsp), %xmm10   # alpha
    mulsd   %xmm2, %xmm10
    movsd   8(%rsp), %xmm11   # beta
    mulsd   %xmm3, %xmm11
    addsd   %xmm11, %xmm10

    movsd   %xmm10, (%r9,%r10,8)

    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow_loop

    addq    $32, %rsp
    popq    %r12
    popq    %rbx
.Ldone:
    ret

.size gesummv, .-gesummv
