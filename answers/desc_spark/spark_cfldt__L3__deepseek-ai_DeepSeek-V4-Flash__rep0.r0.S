.text
.globl spark_cfldt
.type spark_cfldt, @function

spark_cfldt:
    # Arguments:
    #   %rdi = n (long)
    #   %rsi = q (const double*)
    #   %xmm0 = dx
    #   %xmm1 = cfl
    #
    # We need to compute:
    #   max_rate = max over i of (|vel_x[i]| + sqrt(gamma[i]*p[i]/rho[i])) / dx
    #   if max_rate == 0 return DBL_MAX
    #   else return cfl / max_rate

    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Preserve useful constants
    vmovsd %xmm0, -8(%rbp)       # dx
    vmovsd %xmm1, -16(%rbp)      # cfl

    # Load DBL_MAX into a register for later (approx 1.79769e+308)
    movq $0x7FEFFFFFFFFFFFFF, %r8
    vmovq %r8, %xmm7             # xmm7 = DBL_MAX

    # We'll vectorize by processing 4 cells at a time with AVX2
    xorl %eax, %eax              # i = 0
    vxorpd %ymm6, %ymm6, %ymm6   # max_rate accumulator (4 lanes)
    vxorpd %ymm5, %ymm5, %ymm5   # also keep in ymm5 as a backup
    
    # Load dx into ymm0 for scalar ops later, but we'll need it in each vector lane
    vbroadcastsd -8(%rbp), %ymm1 # ymm1 = dx broadcast

    # Determine how many full 4-cells we can process
    movq %rdi, %r9
    shrq $2, %r9                 # r9 = n / 4 (integer div)
    testq %r9, %r9
    jz .Lscalar_loop

    # Main vector loop
.Lvector_loop:
    # Load data for 4 cells
    # q[i + 0]: density, vx, vy, vz, pressure, gamma, energy
    # We process one cell per lane
    leaq (%rsi,%rax,8), %r10     # pointer to q[7*i]

    # density: rho = q[7*i+0]
    vmovupd (%r10), %ymm2         # rho[i..i+3]
    # x-velocity: q[7*i+1]
    vmovupd 8(%r10), %ymm3        # vx[i..i+3]
    # pressure: q[7*i+4]
    vmovupd 32(%r10), %ymm4       # p[i..i+3]
    # gamma: q[7*i+5]
    vmovupd 40(%r10), %ymm5       # gamma[i..i+3]

    # Compute sound speed: sqrt(gamma * p / rho)
    vmulpd %ymm5, %ymm4, %ymm4   # gamma * p
    vdivpd %ymm2, %ymm4, %ymm4   # (gamma * p) / rho
    vsqrtpd %ymm4, %ymm4         # sound speed

    # Add absolute x-velocity
    vandpd .Labs_mask(%rip), %ymm3, %ymm3  # |vx|
    vaddpd %ymm3, %ymm4, %ymm4   # total speed

    # Divide by dx
    vdivpd %ymm1, %ymm4, %ymm4   # rate = speed / dx

    # Update max
    vmaxpd %ymm4, %ymm6, %ymm6

    addq $1, %rax                # i += 1 (processes 4 cells)
    decq %r9
    jnz .Lvector_loop

    # Reduce the 4 lanes of max
    vextractf128 $1, %ymm6, %xmm0
    vmaxpd %xmm0, %xmm6, %xmm6
    vpermilpd $1, %xmm6, %xmm0
    vmaxpd %xmm0, %xmm6, %xmm6
    vmovsd %xmm6, -24(%rbp)      # scalar max_rate

    # Handle remainder (n % 4)
    movq %rdi, %r9
    andq $3, %r9
    testq %r9, %r9
    jz .Ldone

.Lscalar_loop:
    # Process one cell at %rax (index)
    # q index = 7 * i
    imulq $7, %rax, %r10
    leaq (%rsi,%r10,8), %r10

    # Load values
    movsd (%r10), %xmm2          # rho
    movsd 8(%r10), %xmm3         # vx
    movsd 32(%r10), %xmm4        # p
    movsd 40(%r10), %xmm5        # gamma

    # sound speed
    mulsd %xmm5, %xmm4           # gamma * p
    divsd %xmm2, %xmm4           # / rho
    sqrtsd %xmm4, %xmm4          # sqrt

    # |vx|
    andpd .Labs_mask(%rip), %xmm3

    # total speed
    addsd %xmm3, %xmm4

    # divide by dx
    divsd -8(%rbp), %xmm4        # rate

    # max
    maxsd %xmm4, %xmm6

    incq %rax
    decq %r9
    jnz .Lscalar_loop

.Ldone:
    # We now have final scalar max_rate in %xmm6 low lane
    # Check if it's zero
    vxorpd %xmm0, %xmm0, %xmm0
    ucomisd %xmm0, %xmm6
    je .Lzero_rate

    # Compute result = cfl / max_rate
    movsd -16(%rbp), %xmm0
    divsd %xmm6, %xmm0
    jmp .Lreturn

.Lzero_rate:
    movq $0x7FEFFFFFFFFFFFFF, %r8
    vmovq %r8, %xmm0            # DBL_MAX

.Lreturn:
    # Clean up and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret

.section .rodata
.align 16
.Labs_mask:
    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

.size spark_cfldt, .-spark_cfldt
