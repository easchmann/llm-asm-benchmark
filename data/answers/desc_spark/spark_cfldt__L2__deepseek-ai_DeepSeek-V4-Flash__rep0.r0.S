    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    # Arguments:
    #   rdi = n
    #   rsi = q (pointer to array of doubles, 7 per cell)
    #   xmm0 = dx
    #   xmm1 = cfl

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    # Initialize R* = 0.0 (maximum so far) in xmm2
    xorps   %xmm2, %xmm2

    # Compute lambda = 1.0 / dx
    movsd   %xmm0, %xmm3          # xmm3 = dx
    movsd   .L_one(%rip), %xmm4
    divsd   %xmm3, %xmm4          # xmm4 = 1/dx = lambda

    # Initialize loop counter
    movq    %rdi, %rcx            # rcx = n (number of cells)
    testq   %rcx, %rcx
    jle     .L_done               # if n <= 0 (shouldn't happen but handle)

    # r8 = pointer to current cell data (start at q)
    movq    %rsi, %r8

.L_loop:
    # Load cell data:
    # density (q[0])
    movsd   (%r8), %xmm5          # xmm5 = rho
    # x-velocity (q[1])
    movsd   8(%r8), %xmm6         # xmm6 = u
    # pressure (q[4])
    movsd   32(%r8), %xmm7        # xmm7 = p
    # gamma (q[5])
    movsd   40(%r8), %xmm8        # xmm8 = gamma

    # Compute a^2 = gamma * p / rho
    mulsd   %xmm8, %xmm7          # xmm7 = gamma * p
    divsd   %xmm5, %xmm7          # xmm7 = (gamma * p) / rho = a^2

    # Compute a = sqrt(a^2)
    sqrtsd  %xmm7, %xmm7          # xmm7 = a

    # Compute |u|
    # We can use absolute value via sign mask: and with ~0x8000000000000000
    movabsq $0x7FFFFFFFFFFFFFFF, %rax
    movq    %rax, %xmm9
    psubq   %xmm9, %xmm6?         # Wait, need to do sign trick correctly for SSE2
    # Better: use movq + and with mask
    movq    %xmm6, %rax
    andq    %rax, %rax
    # Alternative simple approach: use vandpd (AVX) or use movq and clear sign
    movsd   %xmm6, %xmm9          # copy u
    movq    %xmm9, %rax
    movabsq $0x7FFFFFFFFFFFFFFF, %rdx
    andq    %rdx, %rax
    movq    %rax, %xmm9
    movsd   %xmm9, %xmm6          # xmm6 = |u|

    # s = |u| + a
    addsd   %xmm7, %xmm6          # xmm6 = s

    # R_i = s * lambda
    mulsd   %xmm4, %xmm6          # xmm6 = R_i

    # Compare cfl * R_i > cfl * R*?
    # We just need to compare R_i > R* (since cfl > 0 multiplier cancels)
    # But to keep full precision, we can multiply cfl by each and compare,
    # but simpler: compare R_i > R* and if so, update R*.
    comisd  %xmm6, %xmm2          # compare R* (xmm2) vs R_i (xmm6)
    jae     .L_skip_update        # if R* >= R_i, skip

    # Update R* = R_i
    movsd   %xmm6, %xmm2

.L_skip_update:
    # Advance to next cell: add 7*8 = 56 bytes
    addq    $56, %r8

    # Decrement counter and loop
    decq    %rcx
    jnz     .L_loop

.L_done:
    # Check R* == 0.0
    xorps   %xmm3, %xmm3          # xmm3 = 0.0
    comisd  %xmm2, %xmm3
    je      .L_return_max         # if R* == 0, return DBL_MAX

    # Compute result = cfl / R*
    movsd   %xmm1, %xmm0          # xmm0 = cfl
    divsd   %xmm2, %xmm0          # xmm0 = cfl / R*
    jmp     .L_finish

.L_return_max:
    # Load DBL_MAX
    movsd   .L_dbl_max(%rip), %xmm0

.L_finish:
    # Restore callee-saved registers
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
.L_one:
    .double 1.0
.L_dbl_max:
    .double 1.7976931348623157e+308  # DBL_MAX (largest finite double)
    .size spark_cfldt, .-spark_cfldt
