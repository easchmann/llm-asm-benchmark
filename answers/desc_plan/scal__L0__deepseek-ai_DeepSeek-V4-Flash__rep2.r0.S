    .text
    .globl scal
    .type scal, @function

scal:
    # Save callee-saved registers we use
    pushq %rbx
    pushq %r12

    # Arguments:
    #   %rdi = n
    #   %xmm0 = a
    #   %rsi = x

    # Broadcast a into %ymm1 for vector operations
    vbroadcastsd %xmm0, %ymm1

    # Compute vector loop count and remainder
    movq %rdi, %rax        # copy n to rax
    movq %rax, %rbx        # rbx = n (will be quotient)
    cqto                   # sign-extend rax into rdx:rax (not needed since n>=1, but safe)
    movq $4, %rcx
    divq %rcx              # rax = n/4, rdx = n%4
    movq %rax, %rbx        # rbx = quotient (vector iterations)
    movq %rdx, %r12        # r12 = remainder (scalar elements)

    # Vector loop: process 4 doubles per iteration
    testq %rbx, %rbx
    jz .Lscalar_loop_setup

.Lvector_loop:
    vmovupd (%rsi), %ymm2   # load 4 doubles
    vmulpd %ymm1, %ymm2, %ymm3  # multiply by a
    vmovupd %ymm3, (%rsi)   # store back
    addq $32, %rsi          # move pointer by 32 bytes (4 doubles)
    decq %rbx
    jnz .Lvector_loop

.Lscalar_loop_setup:
    testq %r12, %r12
    jz .Ldone

.Lscalar_loop:
    vmovsd (%rsi), %xmm2    # load 1 double
    vmulsd %xmm0, %xmm2, %xmm2  # multiply by a
    vmovsd %xmm2, (%rsi)    # store back
    addq $8, %rsi           # move pointer by 8 bytes
    decq %r12
    jnz .Lscalar_loop

.Ldone:
    # Restore callee-saved registers
    popq %r12
    popq %rbx
    ret

    .size scal, .-scal
