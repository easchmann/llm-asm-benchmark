# double spark_cfldt(long n, const double *q, double dx, double cfl)
#
# Arguments (SysV AMD64):
#   rdi = n
#   rsi = q
#   xmm0 = dx
#   xmm1 = cfl
#
# For each cell i:
#   rho   = q[7*i+0]
#   vx    = q[7*i+1]
#   p     = q[7*i+4]
#   gamma = q[7*i+5]
#   rate  = (|vx| + sqrt(gamma*p/rho)) / dx
# maxrate = max over all cells of rate
# result = (maxrate == 0) ? DBL_MAX : cfl / maxrate

    .text
    .globl spark_cfldt
    .type spark_cfldt,@function

spark_cfldt:
    # Save dx and cfl (passed in xmm0/xmm1) into stack slots so we can use xmm regs freely.
    sub     $24, %rsp
    movsd   %xmm0, 0(%rsp)      # dx
    movsd   %xmm1, 8(%rsp)      # cfl

    xorpd   %xmm2, %xmm2        # xmm2 = running max rate*dx (we accumulate |vx|+sqrt(...) and divide by dx at the end)
    xor     %rax, %rax          # loop index i

    test    %rdi, %rdi
    jle     .Ldone_loop         # n <= 0 shouldn't happen (n>=1), but guard anyway

.Lloop:
    # compute base offset = i*7*8 = i*56
    mov     %rax, %rcx
    imul    $56, %rcx, %rcx
    add     %rsi, %rcx          # rcx = &q[7*i]

    movsd   0(%rcx), %xmm3      # rho
    movsd   8(%rcx), %xmm4      # vx
    movsd   32(%rcx), %xmm5     # p
    movsd   40(%rcx), %xmm6     # gamma

    # |vx|
    andpd   .Labsmask(%rip), %xmm4

    # gamma*p
    mulsd   %xmm5, %xmm6
    # gamma*p / rho
    divsd   %xmm3, %xmm6
    # sqrt
    sqrtsd  %xmm6, %xmm6

    addsd   %xmm6, %xmm4         # xmm4 = |vx| + sqrt(gamma*p/rho)

    maxsd   %xmm4, %xmm2         # xmm2 = max(xmm2, xmm4)

    inc     %rax
    cmp     %rdi, %rax
    jl      .Lloop

.Ldone_loop:
    # now xmm2 holds max(|vx|+sound speed) over all cells (not yet divided by dx)
    movsd   0(%rsp), %xmm0       # dx
    movsd   8(%rsp), %xmm1       # cfl

    # divide max value by dx to get max rate
    divsd   %xmm0, %xmm2         # xmm2 = maxrate

    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    jne     .Lnonzero
    jp      .Lnonzero            # just in case of NaN, treat as nonzero path (shouldn't happen)

    # maxrate == 0 -> return DBL_MAX
    movq    .LDBLMAX(%rip), %xmm0
    jmp     .Lret

.Lnonzero:
    movapd  %xmm1, %xmm0
    divsd   %xmm2, %xmm0         # cfl / maxrate

.Lret:
    add     $24, %rsp
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .align 8
.LDBLMAX:
    .quad 0x7fefffffffffffff
