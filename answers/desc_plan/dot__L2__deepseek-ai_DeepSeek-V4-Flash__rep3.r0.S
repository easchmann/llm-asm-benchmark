.globl dot
.text

dot:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12

    # rdi = n, rsi = x, rdx = y
    # Initialize
    xorl %r12d, %r12d        # byte offset = 0
    movq %rdi, %rbx          # rbx = remaining count = n

    # Vector accumulator (y0 in xmm0, but we will use ymm0)
    vxorpd %ymm0, %ymm0, %ymm0   # zero accumulator

    # Main loop: while (remaining >= 4)
    cmpq $4, %rbx
    jl .Lscalar

.Lvector:
    # Load 4 doubles from x and y
    vmovupd (%rsi, %r12), %ymm1
    vmovupd (%rdx, %r12), %ymm2
    # Fused multiply-add: acc += x*y
    vfmadd231pd %ymm2, %ymm1, %ymm0
    # Advance
    addq $32, %r12
    subq $4, %rbx
    cmpq $4, %rbx
    jge .Lvector

.Lscalar:
    # Handle remaining 0-3 elements
    testq %rbx, %rbx
    jz .Lreduce

.Lscalar_loop:
    # Load one double from each array
    vmovsd (%rsi, %r12), %xmm1
    vmovsd (%rdx, %r12), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0
    addq $8, %r12
    decq %rbx
    jnz .Lscalar_loop

.Lreduce:
    # Reduce ymm0 (4 doubles) to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1   # upper 128 bits -> xmm1
    vaddpd %xmm1, %xmm0, %xmm0      # add lower + upper (2 doubles each)
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add within xmm0

    # Restore callee-saved registers
    popq %r12
    popq %rbx
    ret
