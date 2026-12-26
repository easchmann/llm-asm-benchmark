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

    # Save registers we'll clobber
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14

    # Save arguments
    mov    %rdi, %r13      # r13 = n
    mov    %rsi, %r12      # r12 = q
    movsd  %xmm0, 16(%rsp)  # save dx
    movsd  %xmm1, 24(%rsp)  # save cfl

    # Load dx and cfl into registers for repeated use
    movsd  16(%rsp), %xmm5   # xmm5 = dx
    movsd  24(%rsp), %xmm4   # xmm4 = cfl

    # lambda = 1.0 / dx
    movabsq $0x3FF0000000000000, %rax  # 1.0 as double
    movsd  %rax, %xmm0
    divsd  %xmm5, %xmm0    # xmm0 = 1.0/dx = lambda
    # Keep lambda in xmm0, but we'll need to save it since xmm0 is volatile
    # Let's store lambda in a different register. We'll use xmm6 for lambda.
    movsd  %xmm0, %xmm6    # xmm6 = lambda

    # Initialize R* = 0
    xor    %rax, %rax
    movsd  %rax, %xmm1     # xmm1 = R* = 0.0

    # Set up loop
    test   %r13, %r13
    je     .Ldone           # if n == 0, skip loop

.Lloop:
    # Cell counter
    xor    %r14, %r14      # cell index i = 0

.Lcell_loop:
    # i = r14
    # base = q + 7*i*8 = q + 56*i
    leaq   (%r12, %r14, 56), %rbx   # rbx = q + 56*i

    # Load density (offset 0), x-velocity (offset 8), pressure (offset 32), gamma (offset 40)
    movsd  0(%rbx), %xmm2     # density rho
    movsd  8(%rbx), %xmm3     # x-velocity u
    movsd  32(%rbx), %xmm5    # pressure p  (reuse xmm5 since dx is saved on stack)
    movsd  40(%rbx), %xmm7    # gamma

    # a_i^2 = gamma * p / rho
    mulsd  %xmm5, %xmm7       # xmm7 = gamma * p
    divsd  %xmm2, %xmm7       # xmm7 = a^2 = gamma*p/rho

    # a = sqrt(a^2)
    sqrtsd %xmm7, %xmm7       # xmm7 = a

    # |u|: clear sign bit of u
    movabsq $0x8000000000000000, %rax
    movsd  %rax, %xmm0
    andnps %xmm0, %xmm3       # xmm3 = |u|

    # s_i = |u| + a
    addsd  %xmm7, %xmm3       # xmm3 = s_i

    # R_i = s_i * lambda
    mulsd  %xmm6, %xmm3       # xmm3 = R_i

    # Compare: if cfl * R_i > cfl * R*, then R* = R_i
    # Since cfl > 0, this is equivalent to R_i > R*, but let's compute as per spec.
    movsd  %xmm4, %xmm0
    mulsd  %xmm3, %xmm0       # xmm0 = cfl * R_i

    movsd  %xmm1, %xmm5
    mulsd  %xmm4, %xmm5       # xmm5 = cfl * R*

    # Compare xmm0 > xmm5
    ucomisd %xmm5, %xmm0
    ja     .Lupdate_R         # if cfl*R_i > cfl*R*, update R*

.Lno_update:
    inc    %r14
    cmp    %r13, %r14
    jb     .Lcell_loop
    jmp    .Ldone

.Lupdate_R:
    movsd  %xmm3, %xmm1       # R* = R_i
    inc    %r14
    cmp    %r13, %r14
    jb     .Lcell_loop

.Ldone:
    # Check if R* == 0
    xor    %rax, %rax
    movsd  %rax, %xmm5
    ucomisd %xmm5, %xmm1      # compare R* with 0
    # If R* <= 0 (i.e., R* == 0 since R* >= 0), return DBL_MAX
    jbe    .Lresult_max

    # result = cfl / R*
    movsd  %xmm4, %xmm0       # cfl
    divsd  %xmm1, %xmm0       # cfl / R*

.Lreturn:
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

.Lresult_max:
    # DBL_MAX = 1.7976931348623157e+308 = 0x7FEFFFFFFFFFFFFF
    movabsq $0x7FEFFFFFFFFFFFFF, %rax
    movsd  %rax, %xmm0
    jmp    .Lreturn

    .size spark_cfldt, .-spark_cfldt
