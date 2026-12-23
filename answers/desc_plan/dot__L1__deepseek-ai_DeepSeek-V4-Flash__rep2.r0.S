.text
.globl dot
dot:
    pushq %rbx

    # Compute n4 = n & ~3 (largest multiple of 4 <= n)
    movq %rdi, %rbx
    andq $-4, %rbx

    # Initialize accumulator to 0.0 in %xmm0
    xorpd %xmm0, %xmm0

    # Check if vector loop is needed
    testq %rbx, %rbx
    jz .tail

    # Vector loop: process 4 doubles per iteration
    xorl %ecx, %ecx          # index i = 0
.Lloop:
    vmovupd (%rsi,%rcx,8), %ymm1   # load x[i..i+3]
    vmovupd (%rdx,%rcx,8), %ymm2   # load y[i..i+3]
    vmulpd %ymm2, %ymm1, %ymm3     # multiply element-wise
    vaddpd %ymm3, %ymm0, %ymm0     # accumulate
    addq $4, %rcx
    cmpq %rbx, %rcx
    jl .Lloop

    # Horizontal sum of the 4 lanes in %ymm0
    vextractf128 $1, %ymm0, %xmm4
    vaddpd %xmm4, %xmm0, %xmm0
    vpshufd $0x4e, %xmm0, %xmm1    # swap high/low 64-bit halves
    vaddsd %xmm1, %xmm0, %xmm0

.tail:
    # Scalar tail: handle remaining n - n4 elements
    movq %rdi, %r8
    subq %rbx, %r8                 # remaining count
    jz .done

    movq %rbx, %rcx                # start index = n4
.Ltail:
    movsd (%rsi,%rcx,8), %xmm1
    movsd (%rdx,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    decq %r8
    jnz .Ltail

.done:
    popq %rbx
    ret
