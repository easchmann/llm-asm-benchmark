    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    # arguments: long n (rdi), const double *q (rsi), double dx (xmm0), double cfl (xmm1)
    # return: double in xmm0

    # We will iterate over cells, compute the maximum rate.
    # rate = (abs(vx) + sqrt(gamma * p / rho)) / dx
    # We'll accumulate maximum in xmm4 (as max of rates)
    # We'll use ymm registers for vectorized computation (4 doubles per loop)

    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rdi, %r12          # n
    movq %rsi, %r13          # q
    vmovsd %xmm0, %xmm5      # dx
    vmovsd %xmm1, %xmm6      # cfl

    # Max rate set to 0.0
    vxorpd %xmm4, %xmm4, %xmm4   # xmm4 = 0.0 (max rate)
    
    # Prepare 1/dx in xmm7
    movsd .Lone, %xmm7
    vdivsd %xmm5, %xmm7, %xmm7   # 1/dx

    # Determine number of 4-cell blocks
    movq %r12, %rax
    movq %r12, %rcx
    shrq $2, %rcx                # number of full 4-cell groups
    andq $3, %rax                # remaining cells (0-3)

    testq %rcx, %rcx
    jz .Lhandle_remainder

    # Process 4 cells at a time
    xorl %r8d, %r8d              # index i = 0
    .Lloop4:
        # load 4 densities (indices 0, 7, 14, 21) -> ymm0
        vmovupd (%r13,%r8,8), %ymm0          # rho
        vmovupd 8(%r13,%r8,8), %ymm1         # vx
        vmovupd 32(%r13,%r8,8), %ymm2        # p
        vmovupd 40(%r13,%r8,8), %ymm3        # gamma

        # compute gamma * p  -> ymm3
        vmulpd %ymm2, %ymm3, %ymm3
        # divide by rho -> ymm3 = (gamma*p)/rho
        vdivpd %ymm0, %ymm3, %ymm3
        # sqrt -> ymm3
        vsqrtpd %ymm3, %ymm3

        # take abs of vx
        vandpd .Labs_mask(%rip), %ymm1, %ymm1
        # add to sound speed
        vaddpd %ymm1, %ymm3, %ymm3

        # multiply by (1/dx)
        vbroadcastsd %xmm7, %ymm0
        vmulpd %ymm0, %ymm3, %ymm3

        # update max
        vmaxpd %ymm3, %ymm4, %ymm4

        addq $28, %r8              # 7 doubles * 4 cells = 28 doubles
        decq %rcx
        jnz .Lloop4

    # Reduce ymm4 to scalar max in xmm4
    vextractf128 $1, %ymm4, %xmm0
    vmaxpd %xmm0, %xmm4, %xmm4
    vpermilpd $1, %xmm4, %xmm0
    vmaxpd %xmm0, %xmm4, %xmm4
    vmovsd %xmm4, %xmm4, %xmm0   # keep in xmm0 for later? We'll just keep in xmm4

.Lhandle_remainder:
    # Process remaining cells one by one
    movq %rax, %rcx
    testq %rcx, %rcx
    jz .Ldone

    # r14 = number of cells processed so far (base offset)
    movq %r12, %r14
    subq %rcx, %r14
    imulq $7, %r14, %r14         # offset in doubles

    .Lloop1:
        # Load individual cell
        movsd (%r13,%r14,8), %xmm0      # rho
        movsd 8(%r13,%r14,8), %xmm1     # vx
        movsd 32(%r13,%r14,8), %xmm2    # p
        movsd 40(%r13,%r14,8), %xmm3    # gamma

        # compute gamma * p / rho
        vmulsd %xmm3, %xmm2, %xmm3
        vdivsd %xmm0, %xmm3, %xmm3
        vsqrtsd %xmm3, %xmm3, %xmm3

        # abs(vx)
        vandpd .Labs_mask(%rip), %xmm1, %xmm1
        vaddsd %xmm1, %xmm3, %xmm3

        # multiply by (1/dx)
        vmulsd %xmm7, %xmm3, %xmm3

        # update max
        vmaxsd %xmm3, %xmm4, %xmm4

        addq $7, %r14
        decq %rcx
        jnz .Lloop1

.Ldone:
    # Now check if max rate is zero
    vxorpd %xmm0, %xmm0, %xmm0
    vucomisd %xmm4, %xmm0
    jp .Lnonzero       # if NaN, treat as nonzero
    je .Lzero_max

.Lnonzero:
    # result = cfl / max_rate
    vmovsd %xmm6, %xmm0
    vdivsd %xmm4, %xmm0, %xmm0
    jmp .Lexit

.Lzero_max:
    # return DBL_MAX
    movsd .Lmax_double(%rip), %xmm0

.Lexit:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .rodata
    .align 16
.Labs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lzero:
    .double 0.0
.Lone:
    .double 1.0
.Lmax_double:
    .double 1.7976931348623157e+308   # DBL_MAX

    .size spark_cfldt, .-spark_cfldt
