    .globl spark_cfldt
    .text
    .p2align 4
    .type spark_cfldt, @function

spark_cfldt:
    # Arguments:
    #   rdi = n
    #   rsi = q (pointer to array of doubles)
    #   xmm0 = dx
    #   xmm1 = cfl
    #
    # Return value in xmm0

    # Save registers we'll clobber
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14

    # Store arguments to local variables / save them
    mov    %rdi, %r13      # n
    mov    %rsi, %r12      # q
    movsd  %xmm0, 16(%rsp)  # dx
    movsd  %xmm1, 24(%rsp)  # cfl

    # Load dx and cfl into registers for repeated use
    movsd  16(%rsp), %xmm5   # xmm5 = dx
    movsd  24(%rsp), %xmm4   # xmm4 = cfl

    # lambda = 1.0 / dx
    movsd  16(%rsp), %xmm0
    movabsq $0x4330000000000000, %rax  # 1.0
    movsd  %rax, %xmm0
    divsd  %xmm5, %xmm0    # xmm0 = 1.0/dx = lambda

    # Initialize R* = 0
    movabsq $0x0, %rax
    movsd  %rax, %xmm1     # xmm1 = R* = 0.0

    # Set up loop
    test   %r13, %r13
    je     .Ldone           # if n == 0, skip loop (but problem says n >= 1, still safe)

.Lloop:
    # Current cell index in r14 (starts at 0)
    # We'll iterate through cells

    # Initialize cell counter
    xor    %r14, %r14      # cell index i = 0

.Lcell_loop:
    # i = r14
    # base = q + 7*i*8 = q + 56*i
    # Compute offset: 56 * i
    leaq   (%r12, %r14, 56), %rbx   # rbx = q + 56*i

    # Load density (offset 0), x-velocity (offset 8), pressure (offset 32), gamma (offset 40)
    movsd  0(%rbx), %xmm0     # density rho
    movsd  8(%rbx), %xmm2     # x-velocity u
    movsd  32(%rbx), %xmm3    # pressure p
    movsd  40(%rbx), %xmm6    # gamma

    # a_i^2 = gamma * p / rho
    # a^2 = gamma * p / rho
    mulsd  %xmm3, %xmm6       # xmm6 = gamma * p
    divsd  %xmm0, %xmm6       # xmm6 = a^2 = gamma*p/rho

    # a = sqrt(a^2)
    sqrtsd %xmm6, %xmm6       # xmm6 = a

    # |u|
    # Take absolute value of u
    movsd  %xmm2, %xmm7
    # Flip sign bit: if u < 0, set sign bit to 0
    movabsq $0x8000000000000000, %rax
    movsd  %rax, %xmm3
    andnps %xmm3, %xmm7       # xmm7 = |u| (clear sign bit)

    # s_i = |u| + a
    addsd  %xmm6, %xmm7       # xmm7 = s_i

    # R_i = s_i * lambda
    mulsd  %xmm0, %xmm7       # xmm7 = R_i (lambda was in xmm0, but we overwrote it!)

    # Wait, xmm0 was overwritten. Let me reload lambda.
    # Actually let me restructure: store lambda in a dedicated register.

    # Let me redo this more carefully. I'll use:
    # xmm0 = lambda (keep it constant)
    # Let me restart the computation with clearer register usage.

    # Actually, let me just reload lambda each time or keep it in a register.
    # Let me use xmm6 for lambda permanently.

    # Let me restart with better register allocation:
    # xmm6 = lambda (1/dx)
    # xmm4 = cfl
    # xmm1 = R*

    # Reload lambda into xmm6
    movsd  16(%rsp), %xmm0
    movabsq $0x4330000000000000, %rax
    movsd  %rax, %xmm0
    divsd  16(%rsp), %xmm6   # xmm6 = 1.0/dx

    # Now compute R_i again properly
    # We need: s_i * lambda
    # s_i is in xmm7 (from above, but we used xmm0 which got clobbered)

    # Let me completely redo the cell computation with clean registers:
    # Use:
    #   xmm0: temp
    #   xmm2: temp
    #   xmm3: temp
    #   xmm5: temp
    #   xmm6: lambda (1/dx)
    #   xmm7: s_i
    #   xmm1: R*
    #   xmm4: cfl

    # Reload needed values
    movsd  0(%rbx), %xmm0     # density rho
    movsd  8(%rbx), %xmm2     # x-velocity u
    movsd  32(%rbx), %xmm3    # pressure p
    movsd  40(%rbx), %xmm5    # gamma

    # a^2 = gamma * p / rho
    mulsd  %xmm3, %xmm5       # xmm5 = gamma * p
    divsd  %xmm0, %xmm5       # xmm5 = a^2
    sqrtsd %xmm5, %xmm5       # xmm5 = a

    # |u|
    movabsq $0x8000000000000000, %rax
    movsd  %rax, %xmm0
    andnps %xmm0, %xmm2       # xmm2 = |u|

    # s_i = |u| + a
    addsd  %xmm5, %xmm2       # xmm2 = s_i

    # R_i = s_i * lambda
    mulsd  %xmm6, %xmm2       # xmm2 = R_i

    # Compare: if cfl * R_i > cfl * R*, then R* = R_i
    # Equivalent to: if R_i > R* (since cfl > 0), but to be safe and match spec:
    # cfl*R_i > cfl*R*  <=>  R_i > R* (for cfl > 0)
    # But let's compute cfl*R_i and cfl*R* as per spec for correctness.

    # Actually, since cfl > 0, comparing R_i > R* is equivalent. But let's follow the spec literally.
    # temp1 = cfl * R_i
    # temp2 = cfl * R*
    # if temp1 > temp2, R* = R_i

    movsd  %xmm4, %xmm0
    mulsd  %xmm2, %xmm0       # xmm0 = cfl * R_i

    movsd  %xmm1, %xmm3
    mulsd  %xmm4, %xmm3       # xmm3 = cfl * R*

    # Compare xmm0 > xmm3
    ucomisd %xmm3, %xmm0
    ja     .Lupdate_R         # if cfl*R_i > cfl*R*, update

    # Check for NaN: ucomisd sets ZF, PF, CF
    # If PF set, either is NaN. Spec says inputs are well-defined so skip.

.Lno_update:
    inc    %r14
    cmp    %r13, %r14
    jb     .Lcell_loop
    jmp    .Ldone

.Lupdate_R:
    movsd  %xmm2, %xmm1       # R* = R_i
    inc    %r14
    cmp    %r13, %r14
    jb     .Lcell_loop

.Ldone:
    # Check if R* == 0
    movsd  %xmm1, %xmm0
    movabsq $0x0, %rax
    movsd  %rax, %xmm1
    ucomisd %xmm1, %xmm0
    jbe    .Lresult_max       # if R* <= 0 (i.e., R* == 0 since R* >= 0), return DBL_MAX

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
