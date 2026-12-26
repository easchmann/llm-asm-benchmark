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

# DBL_MAX = 1.7976931348623157e+308
# In IEEE 754 double: 0x7FEFFFFFFFFFFFFF
# We'll load it as a .double constant.

spark_cfldt:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    # Save caller-saved registers we might clobber
    pushq   %rax

    # %rdi = n
    # %rsi = q
    # %xmm0 = dx
    # %xmm1 = cfl

    # Save dx and cfl to stack or registers
    movapd  %xmm0, 0(%rsp)    # save dx
    movapd  %xmm1, 16(%rsp)   # save cfl

    # n = %rdi, q = %rsi
    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = q

    # If n == 0 (shouldn't happen per spec, but handle gracefully)
    cmpq    $0, %r12
    je      .Lret_max

    # Initialize R* = 0.0
    xorpd   %xmm2, %xmm2      # xmm2 = 0.0 = R_star

    # lambda = 1.0 / dx
    movapd  0(%rsp), %xmm3    # xmm3 = dx
    andpd   %xmm3, %xmm3       # abs(dx) — dx is positive per spec, but safe
    # Actually dx is positive, so just use it
    # Compute 1.0/dx
    movsd   .Lone(%rip), %xmm4  # xmm4 = 1.0
    divsd   %xmm3, %xmm4        # xmm4 = 1.0/dx = lambda

.Lloop:
    # Current cell index in %rax (we'll use %rax as index counter)
    # Actually let's use a separate register. Let me restructure.
    #
    # I'll use %rax as the loop index, starting at 0.
    # But I need to be careful: I've been using other registers.
    # Let me use %rcx as the loop index.

    # Wait, I haven't started the loop yet. Let me restructure.
    # Actually I jumped to .Lloop but didn't initialize the index. Let me redo.

    jmp     .Lloop_init

.Lret_max:
    # R* = 0, return DBL_MAX
    movsd   .Ldbl_max(%rip), %xmm0
    jmp     .Lepilogue

.Lepilogue:
    popq    %rax
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.Lloop_init:
    xorq    %rcx, %rcx        # loop index i = 0

.Lloop_body:
    # i = %rcx
    # Check if i >= n
    cmpq    %r12, %rcx
    jae     .Ldone_loop

    # cell_base = q + i * 56  (7 * 8 = 56 bytes per cell)
    leaq    (%r13, %rcx, 56), %rbx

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

    # |u|
    movapd  %xmm6, %xmm9
    andpd   %xmm9, %xmm9       # this doesn't give abs; use andnpd with sign mask
    # Better: use andpd with a mask that clears the sign bit
    # Sign mask for double: 0x8000000000000000
    # andnpd xmm, xmm gives abs
    andnpd  %xmm9, %xmm9       # xmm9 = |u|  (andnpd with itself = clear sign bit)
    # Wait: andnpd %xmm9, %xmm9: the first operand is the mask. 
    # andnpd dst, src: dst = (~src) & dst... no.
    # AT&T syntax: andnpd xmm1, xmm2  =>  xmm1 = xmm1 & (~xmm2)
    # So to get abs of xmm6: we need to clear the sign bit.
    # Use: andpd with mask 0x7FFFFFFFFFFFFFFF
    # Or: andnpd with the value itself: 
    #   andnpd %xmm6, %xmm6 => xmm6 = xmm6 & (~xmm6) which is 0. Wrong.
    # 
    # Correct approach: 
    #   movapd %xmm6, %xmm9
    #   andpd %xmm9, mask  where mask = 0x7FFFFFFFFFFFFFFF
    # Or use:
    #   xorpd with sign bit: movapd sign_mask, %xmm9; xorpd %xmm6, %xmm9 => |u|? No, that flips all bits where sign is 1, which is just the sign bit. So xorpd with 0x8000000000000000 gives abs.
    # 
    # Let me use a mask constant.

    # Actually, simplest: use andpd with a mask that has all bits set except the sign bit.
    # I'll define a constant mask.

    # Let me just use: andnpd with the sign-bit mask
    # andnpd %signmask, %xmm6 => xmm6 = signmask & (~xmm6)... no.
    # 
    # In AT&T: andnpd xmm1, xmm2 => xmm1 = xmm1 & (~xmm2)
    # So if I do: andnpd %mask, %xmm6 where mask has the sign bit set:
    #   result = mask & (~xmm6)
    # If mask = 0x8000000000000000 (sign bit only), then:
    #   result = signbit & (~xmm6) — that's just the sign bit if u is negative. Not abs.
    #
    # For abs: I want to clear the sign bit.
    # andpd %mask2, %xmm6 where mask2 = 0x7FFFFFFFFFFFFFFF
    #   result = mask2 & xmm6 = clears sign bit = abs.
    #
    # Let me use andpd.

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
    ucomisd %xmm2, %xmm2       # self-compare; always not unordered
    # Better: compare with zero
    xorpd   %xmm5, %xmm5       # xmm5 = 0.0
    ucomisd %xmm2, %xmm5       # compare 0.0 with R*
    # If R* == 0, we want DBL_MAX
    # ucomisd sets: if 0.0 == R*, ZF=1
    je      .Lreturn_max

    # result = cfl / R*
    movapd  16(%rsp), %xmm5    # xmm5 = cfl
    divsd   %xmm2, %xmm5       # xmm5 = cfl / R*
    movapd  %xmm5, %xmm0       # return value

    jmp     .Lepilogue

.Lreturn_max:
    movsd   .Ldbl_max(%rip), %xmm0
    jmp     .Lepilogue

    # Align data
    .align 8
.Ldbl_max:
    .double 1.7976931348623157e+308  # DBL_MAX

.Lone:
    .double 1.0

.Labs_mask:
    .double 9.223372036854775808e+18  # 0x7FFFFFFFFFFFFFFF

    .section .note.GNU-stack,"",@progbits
    .size spark_cfldt, .-spark_cfldt
