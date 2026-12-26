    .globl spark_cfldt
    .text
    .p2align 4
    .type spark_cfldt, @function

spark_cfldt:
    # Arguments (System V AMD64 ABI):
    #   %rdi = n
    #   %rsi = q (pointer to array of doubles)
    #   %xmm0 = dx
    #   %xmm1 = cfl
    #
    # Return value in %xmm0

    # Save registers we'll clobber (callee-saved: rbx, r12, r13, r14, rbp)
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14

    # We need to save the arguments since we'll use %xmm0 and %xmm1 for computation
    # n and q are in general registers, so save them
    mov    %rdi, %r13      # r13 = n
    mov    %rsi, %r12      # r12 = q

    # Save dx and cfl to stack (they're in xmm0 and xmm1)
    # We'll use a small stack frame
    sub    $16, %rsp

    movsd  %xmm0, (%rsp)    # save dx
    movsd  %xmm1, 8(%rsp)   # save cfl

    # Load dx and cfl into registers we'll use
    movsd  (%rsp), %xmm5     # xmm5 = dx
    movsd  8(%rsp), %xmm4    # xmm4 = cfl

    # lambda = 1.0 / dx
    # 1.0 as double is 0x3FF0000000000000
    movabsq $0x3FF0000000000000, %rax
    movq   %rax, %xmm0
    divsd  %xmm5, %xmm0      # xmm0 = 1.0/dx = lambda
    movsd  %xmm0, %xmm6      # xmm6 = lambda

    # Initialize R* = 0
    xor    %rax, %rax
    movq   %rax, %xmm1       # xmm1 = R* = 0.0

    # Set up loop
    test   %r13, %r13
    je     .Ldone            # if n == 0, skip loop

    # i = 0
    xor    %r14, %r14

.Lcell_loop:
    # i = r14
    # base = q + 7*i*8 = q + 56*i
    mov    %r14, %rax
    imul   $7, %rax
    leaq   (%r12, %rax, 8), %rbx   # rbx = q + 56*i

    # Load density (offset 0), x-velocity (offset 8), pressure (offset 32), gamma (offset 40)
    movsd  0(%rbx), %xmm2      # density rho
    movsd  8(%rbx), %xmm3      # x-velocity u
    movsd  32(%rbx), %xmm5     # pressure p
    movsd  40(%rbx), %xmm7     # gamma

    # a_i^2 = gamma * p / rho
    mulsd  %xmm5, %xmm7        # xmm7 = gamma * p
    divsd  %xmm2, %xmm7        # xmm7 = a^2 = gamma*p/rho

    # a = sqrt(a^2)
    sqrtsd %xmm7, %xmm7        # xmm7 = a

    # |u|: clear sign bit of u
    movabsq $0x8000000000000000, %rax
    movq   %rax, %xmm0
    andnps %xmm0, %xmm3        # xmm3 = |u|

    # s_i = |u| + a
    addsd  %xmm7, %xmm3        # xmm3 = s_i

    # R_i = s_i * lambda
    mulsd  %xmm6, %xmm3        # xmm3 = R_i

    # Compare: if R_i > R*, then R* = R_i
    ucomisd %xmm1, %xmm3       # compare R_i (xmm3) with R* (xmm1)
    ja     .Lupdate_R

    # No update
    inc    %r14
    cmp    %r13, %r14
    jb     .Lcell_loop
    jmp    .Ldone

.Lupdate_R:
    movsd  %xmm3, %xmm1        # R* = R_i
    inc    %r14
    cmp    %r13, %r14
    jb     .Lcell_loop

.Ldone:
    # Check if R* == 0
    xor    %rax, %rax
    movq   %rax, %xmm5
    ucomisd %xmm5, %xmm1       # compare R* with 0
    # If R* <= 0 (i.e., R* == 0), return DBL_MAX
    jbe    .Lresult_max

    # result = cfl / R*
    movsd  %xmm4, %xmm0        # cfl
    divsd  %xmm1, %xmm0        # cfl / R*

.Lreturn:
    add    $16, %rsp
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

.Lresult_max:
    # DBL_MAX = 1.7976931348623157e+308 = 0x7FEFFFFFFFFFFFFF
    movabsq $0x7FEFFFFFFFFFFFFF, %rax
    movq   %rax, %xmm0
    jmp    .Lreturn

    .size spark_cfldt, .-spark_cfldt
