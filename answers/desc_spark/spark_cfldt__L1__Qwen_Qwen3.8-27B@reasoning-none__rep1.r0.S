# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
# double spark_cfldt(long n, const double *q, double dx, double cfl)

.text
.globl spark_cfldt
.type spark_cfldt, @function

.section .rodata
.align 8
.Ldbl_max:
    .quad 0x7FEFFFFFFFFFFFFF   # DBL_MAX
.Lone:
    .quad 0x3FF0000000000000   # 1.0

.text
spark_cfldt:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    # Save dx and cfl to stack
    subq    $32, %rsp
    movsd   %xmm0, 0(%rsp)   # save dx
    movsd   %xmm1, 8(%rsp)   # save cfl

    # n in %rdi, q in %rsi

    # If n == 0, maxrate stays 0
    cmpq    $0, %rdi
    je      .Lafter_loop

    # Precompute inv_dx = 1.0 / dx
    movsd   0(%rsp), %xmm0   # xmm0 = dx
    movsd   .Lone(%rip), %xmm1  # xmm1 = 1.0
    divsd   %xmm0, %xmm1       # xmm1 = 1.0 / dx = inv_dx
    movsd   %xmm1, 16(%rsp)   # save inv_dx

    # Initialize maxrate = 0.0
    xorpd   %xmm2, %xmm2     # xmm2 = maxrate

    # Loop
    xorq    %rcx, %rcx       # i = 0
    movq    %rsi, %rdx       # rdx = q

.Lloop:
    # Load rho at rdx+0
    movsd   (%rdx), %xmm3    # rho

    # Load u at rdx+8
    movsd   8(%rdx), %xmm4   # u

    # Compute |u|: u*u then sqrt
    mulsd   %xmm4, %xmm4     # u*u
    sqrtsd  %xmm4, %xmm4     # |u|

    # Load p at rdx+32
    movsd   32(%rdx), %xmm5  # p

    # Load gamma at rdx+40
    movsd   40(%rdx), %xmm6  # gamma

    # c = sqrt(gamma * p / rho)
    mulsd   %xmm6, %xmm5     # gamma * p
    divsd   %xmm3, %xmm5     # gamma * p / rho
    sqrtsd  %xmm5, %xmm5     # c

    # rate_num = |u| + c
    addsd   %xmm5, %xmm4     # |u| + c

    # rate = rate_num * inv_dx
    movsd   16(%rsp), %xmm5  # inv_dx
    mulsd   %xmm5, %xmm4     # rate

    # If rate > maxrate, update maxrate
    # Compare xmm4 (rate) with xmm2 (maxrate)
    # ucomisd %xmm2, %xmm4: compares xmm4 - xmm2
    # If rate > maxrate, CF=0 and ZF=0
    ucomisd %xmm2, %xmm4
    ja      .Lupdate_max     # jump if above (rate > maxrate)
    jmp     .Lnext_cell

.Lupdate_max:
    movapd  %xmm4, %xmm2     # maxrate = rate

.Lnext_cell:
    addq    $56, %rdx        # 7 * 8 = 56 bytes per cell
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Lafter_loop:
    # Check if maxrate == 0
    # Compare xmm2 with 0.0
    xorpd   %xmm0, %xmm0     # xmm0 = 0.0
    ucomisd %xmm2, %xmm0     # compare 0.0 with maxrate
    je      .Lmax_zero

    # result = cfl / maxrate
    movsd   8(%rsp), %xmm0   # cfl
    divsd   %xmm2, %xmm0     # cfl / maxrate
    jmp     .Lfinish

.Lmax_zero:
    movsd   .Ldbl_max(%rip), %xmm0  # DBL_MAX

.Lfinish:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spark_cfldt, .-spark_cfldt
