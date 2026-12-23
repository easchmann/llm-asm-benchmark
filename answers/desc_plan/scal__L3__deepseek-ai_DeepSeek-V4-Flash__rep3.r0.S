.globl scal
.type scal, @function

scal:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12

    # Load arguments
    movq %rdi, %rbx        # rbx = n
    movq %rdx, %r12        # r12 = x

    # Compute main_count = n / 4, remainder = n % 4
    movq %rbx, %rax
    shrq $2, %rax          # rax = n / 4
    movq %rbx, %rcx
    andq $3, %rcx          # rcx = n % 4

    # Broadcast a to all lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

    # Main vector loop: process 4 doubles per iteration
    testq %rax, %rax
    jz .Lremainder         # if main_count == 0, skip loop

    xorl %r8d, %r8d        # loop index i = 0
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
    movq %r12, %r8
    movq %rbx, %r9
    andq $-4, %r9          # r9 = n - (n % 4)
    leaq (%r12,%r9,8), %r8 # r8 = x + (main_count*4)*8

    movq %rcx, %r10
.Lrem_loop:
    movsd (%r8), %xmm0
    mulsd %xmm1, %xmm0     # scalar multiply (lower 64 bits of xmm1)
    movsd %xmm0, (%r8)
    addq $8, %r8
    decq %r10
    jnz .Lrem_loop

.Ldone:
    # Restore callee-saved registers
    popq %r12
    popq %rbx
    ret
