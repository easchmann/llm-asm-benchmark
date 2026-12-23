# x86-64 AT&T syntax, GNU assembler
# System V ABI for x86-64 Linux
#
# double spark_cfldt(long n, const double *q, double dx, double cfl)
#
# Argument register mapping (System V):
#   %rdi = n
#   %rsi = q (pointer to array of 7 doubles per cell)
#   %xmm0 = dx
#   %xmm1 = cfl
#
# Return: %xmm0 = result
#
# Each cell i has 7 doubles:
#   [0] density (rho)
#   [1] x-velocity (u)
#   [2] y-velocity
#   [3] z-velocity
#   [4] pressure (p)
#   [5] gamma
#   [6] internal energy
#
# We need: a_i^2 = gamma * p / rho
#          s_i = |u| + sqrt(a_i^2)
#          R_i = s_i / dx
#          R* = max(0, max_i R_i)
#          result = cfl / R* if R* != 0, else DBL_MAX

    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    # We need to save our work. Let's use a frame.
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    # %rdi = n
    # %rsi = q
    # %xmm0 = dx
    # %xmm1 = cfl

    # Save dx and cfl to stack
    # Stack after pushes:
    # 0(%rbp) = saved rbp
    # -8(%rbp) = saved r12
    # -16(%rbp) = saved r13
    # -24(%rbp) = saved r14
    # -32(%rbp) = saved r15
    # -40(%rbp) = saved rbx
    # Let's use %rsp based offsets for simplicity, but since we pushed rbp,
    # let's just use fixed offsets from rsp before any more pushes.
    # Actually, let's just use the current rsp.
    # Current stack:
    # rsp+0: saved rbp
    # rsp+8: saved r12
    # rsp+16: saved r13
    # rsp+24: saved r14
    # rsp+32: saved r15
    # rsp+40: saved rbx
    # We can save dx and cfl at rsp+48 and rsp+56

    movapd  %xmm0, 48(%rsp)    # save dx
    movapd  %xmm1, 56(%rsp)    # save cfl

    # n = %rdi, q = %rsi
    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = q

    # If n <= 0 (shouldn't happen per spec, but handle gracefully)
    # Per spec n is at least 1, but let's be safe.
    cmpq    $0, %r12
    jle     .Lret_max

    # Initialize R* = 0.0
    xorpd   %xmm2, %xmm2      # xmm2 = 0.0 = R_star

    # lambda = 1.0 / dx
    movapd  48(%rsp), %xmm3    # xmm3 = dx
    # Compute 1.0/dx
    movsd   .Lone(%rip), %xmm4  # xmm4 = 1.0
    divsd   %xmm3, %xmm4        # xmm4 = 1.0/dx = lambda

    xorq    %rcx, %rcx        # loop index i = 0

.Lloop_body:
    # i = %rcx
    # Check if i >= n
    cmpq    %r12, %rcx
    jae     .Ldone_loop

    # cell_base = q + i * 56  (7 * 8 = 56 bytes per cell)
    movq    %rcx, %rax
    imulq   $56, %rax
    leaq    (%r13, %rax), %rbx

    # Load values:
    #   density  = q[7*i + 0] at offset 0
    #   u        = q[7*i + 1] at offset 8
    #   pressure = q[7*i + 4] at offset 32
    #   gamma    = q[7*i + 5] at offset 40

    movsd   0(%rbx), %xmm5     # xmm5 = rho
    movsd   8(%rbx), %xmm6     # xmm6 = u
    movsd   32(%rbx), %xmm7    # xmm7 = p
    movsd   40(%rbx), %xmm8    # xmm8 = gamma

    # a_i^2 = gamma * p / rho
    mulsd   %xmm7, %xmm8       # xmm8 = gamma * p
    divsd   %xmm5, %xmm8       # xmm8 = (gamma * p) / rho = a_i^2

    # a_i = sqrt(a_i^2)
    sqrtsd  %xmm8, %xmm8       # xmm8 = a_i

    # |u|: use andpd with mask that clears sign bit
    movapd  %xmm6, %xmm9
    andpd   .Labs_mask(%rip), %xmm9   # xmm9 = |u|

    # s_i = |u| + a_i
    addsd   %xmm8, %xmm9       # xmm9 = |u| + a_i = s_i

    # R_i = s_i * lambda  (lambda = 1/dx, in xmm4)
    mulsd   %xmm4, %xmm9       # xmm9 = R_i

    # Compare R_i with R* (xmm2)
    # If R_i > R*, then R* = R_i
    # Use ucomisd
    ucomisd %xmm2, %xmm9       # compare xmm9 (R_i) with xmm2 (R*)
    ja      .Lupdate_rstar     # if R_i > R* (unsigned, i.e., normal comparison for non-NaN)
    jmp     .Lnext_cell

.Lupdate_rstar:
    movapd  %xmm9, %xmm2       # R* = R_i

.Lnext_cell:
    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Lloop_body

.Ldone_loop:
    # R* is in xmm2
    # Check if R* == 0
    xorpd   %xmm5, %xmm5       # xmm5 = 0.0
    ucomisd %xmm2, %xmm5       # compare 0.0 with R*
    # If R* == 0, we want DBL_MAX
    # ucomisd sets: if 0.0 == R*, ZF=1
    je      .Lreturn_max

    # result = cfl / R*
    movapd  56(%rsp), %xmm5    # xmm5 = cfl
    divsd   %xmm2, %xmm5       # xmm5 = cfl / R*
    movapd  %xmm5, %xmm0       # return value

    jmp     .Lepilogue

.Lret_max:
    # R* = 0, return DBL_MAX
    movsd   .Ldbl_max(%rip), %xmm0
    jmp     .Lepilogue

.Lreturn_max:
    movsd   .Ldbl_max(%rip), %xmm0
    jmp     .Lepilogue

.Lepilogue:
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    # Align data
    .align 8
.Ldbl_max:
    .double 1.7976931348623157e+308  # DBL_MAX

.Lone:
    .double 1.0

.Labs_mask:
    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

    .section .note.GNU-stack,"",@progbits
