.globl scal
.type scal, @function

scal:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13

    # Load arguments
    movq %rdi, %rbx        # rbx = n
    movq %rdx, %r12        # r12 = x

    # Keep original a in xmm2
    vmovapd %xmm0, %xmm2   # xmm2 = a (original scalar)

    # Broadcast a to all lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

    # Compute main_count = n / 4, remainder = n % 4
    movq %rbx, %rax
    shrq $2, %rax          # rax = n / 4
    movq %rbx, %rcx
    andq $3, %rcx          # rcx = n % 4

    # Main vector loop: process 4 doubles per iteration
    testq %rax, %rax
    jz .Lremainder         # if main_count == 0, skip loop

    xorl %r8d, %r8d        # loop index i = 0 (in terms of doubles)
.Lmain_loop:
    vmovupd (%r12,%r8,8), %ymm0   # load 4 doubles
    vmulpd %ymm1, %ymm0, %ymm0    # multiply by a
    vmovupd %ymm0, (%r12,%r8,8)   # store back
    addq $4, %r8                  # move to next group of 4
    decq %rax
    jnz .Lmain_loop

.Lremainder:
    # Process remaining 0..3 elements one at a time
    testq %rcx, %rcx
    jz .Ldone

    # Compute pointer to first remainder element
    movq %rbx, %r9
    andq $-4, %r9          # r9 = n - (n % 4) = main_count*4
    leaq (%r12,%r9,8), %r8 # r8 = x + (main_count*4)*8

    movq %rcx, %r10        # r10 = remainder count
    xorl %r11d, %r11d      # loop counter j = 0
.Lrem_loop:
    movsd (%r8,%r11,8), %xmm0   # load double
    mulsd %xmm2, %xmm0     # multiply by a (scalar)
    movsd %xmm0, (%r8,%r11,8)   # store back
    incq %r11
    cmpq %r10, %r11
    jl .Lrem_loop

.Ldone:
    # Restore callee-saved registers
    popq %r13
    popq %r12
    popq %rbx
    ret

.size scal, .-scal
