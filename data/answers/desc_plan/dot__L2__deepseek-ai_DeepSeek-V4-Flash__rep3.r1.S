.globl dot
.text

dot:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12

    # rdi = n, rsi = x, rdx = y
    xorl %r12d, %r12d        # byte offset = 0
    movq %rdi, %rbx          # rbx = remaining count = n

    # Vector accumulator (ymm0)
    vxorpd %ymm0, %ymm0, %ymm0

    # Main loop: while (remaining >= 4)
    cmpq $4, %rbx
    jl .Ltail

.Lvector:
    vmovupd (%rsi, %r12), %ymm1
    vmovupd (%rdx, %r12), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq $32, %r12
    subq $4, %rbx
    cmpq $4, %rbx
    jge .Lvector

    # Reduce vector accumulator to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = (low2 + high2) as two doubles
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0 = [sum, sum] (both lanes equal)

    # Now xmm0[0] holds the vector part sum.

.Ltail:
    # Tail loop: process remaining 0-3 elements
    testq %rbx, %rbx
    jz .Ldone

    # Use xmm1 as scalar accumulator for tail
    vxorpd %xmm1, %xmm1, %xmm1

.Ltail_loop:
    vmovsd (%rsi, %r12), %xmm2
    vmovsd (%rdx, %r12), %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm1
    addq $8, %r12
    decq %rbx
    jnz .Ltail_loop

    # Add tail accumulator to vector result
    vaddsd %xmm1, %xmm0, %xmm0

.Ldone:
    # Restore callee-saved registers
    popq %r12
    popq %rbx
    ret
