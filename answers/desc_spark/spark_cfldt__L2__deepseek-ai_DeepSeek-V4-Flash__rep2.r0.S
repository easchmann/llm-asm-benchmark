.text
.globl spark_cfldt
.type spark_cfldt, @function

# spark_cfldt(long n, const double *q, double dx, double cfl)
# Arguments:
#   rdi = n
#   rsi = q
#   xmm0 = dx
#   xmm1 = cfl
# Returns in xmm0

spark_cfldt:
    pushq %rbp
    movq  %rsp, %rbp

    # Save callee-saved registers we use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # Initialize R* = 0 in xmm2 (or xmm4 for portability)
    xorpd %xmm2, %xmm2          # R* = 0.0

    # Prepare constants
    movsd %xmm0, %xmm3          # xmm3 = dx (lambda = 1/dx will be computed)
    movsd %xmm1, %xmm4          # xmm4 = cfl

    # Compute lambda = 1.0 / dx
    movsd .Lone(%rip), %xmm5
    divsd %xmm3, %xmm5          # xmm5 = lambda

    # Loop over cells: i = rdi (n)
    movq  %rdi, %rcx            # loop counter = n
    testq %rcx, %rcx
    jle   .Ldone

    # Set up stride: 7 doubles per cell = 56 bytes
    movq  $7, %rax
    imulq $8, %rax, %r8         # r8 = 56

    xorq  %r9, %r9              # offset = 0

.Lloop:
    # Load q[offset + 0] : rho
    movsd (%rsi, %r9), %xmm6    # xmm6 = rho
    # Load q[offset + 1] : u (x-velocity)
    movsd 8(%rsi, %r9), %xmm7   # xmm7 = u
    # Load q[offset + 4] : p
    movsd 32(%rsi, %r9), %xmm8  # xmm8 = p
    # Load q[offset + 5] : gamma
    movsd 40(%rsi, %r9), %xmm9  # xmm9 = gamma

    # a^2 = gamma * p / rho
    mulsd %xmm8, %xmm9          # xmm9 = gamma * p
    divsd %xmm6, %xmm9          # xmm9 = a^2

    # sqrt(a^2) -> xmm10
    sqrtsd %xmm9, %xmm10        # xmm10 = a

    # s = |u| + a
    movapd %xmm7, %xmm11
    andpd  .Labsmask(%rip), %xmm11  # absolute value
    addsd %xmm10, %xmm11        # xmm11 = s

    # R_i = s * lambda
    mulsd %xmm5, %xmm11         # xmm11 = R_i

    # Compare with current R*
    comisd %xmm2, %xmm11
    jbe   .Lskip               # if R_i <= R*, skip

    # Update R*
    movapd %xmm11, %xmm2        # R* = R_i

.Lskip:
    addq %r8, %r9               # offset += 56
    decq %rcx
    jnz  .Lloop

.Ldone:
    # Now compute result: cfl / R*
    # Check if R* == 0
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm2
    jp   .Lnan_check            # NaN? unlikely, but handle
    je   .Lzero                 # if equal, R* == 0 -> return DBL_MAX

    # cfl / R*
    movapd %xmm4, %xmm0         # xmm0 = cfl
    divsd %xmm2, %xmm0          # xmm0 = cfl / R*
    jmp  .Lreturn

.Lnan_check:
    # If R* = NaN (shouldn't happen), treat as zero? We'll return DBL_MAX for safety
    jmp  .Lzero

.Lzero:
    # Return DBL_MAX
    movsd .Lmax(%rip), %xmm0

.Lreturn:
    # Restore callee-saved registers
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.Lone:    .double 1.0
.Labsmask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff  # not actually used for double
.Lmax:    .double 1.7976931348623157e+308   # DBL_MAX

.size spark_cfldt, .-spark_cfldt
