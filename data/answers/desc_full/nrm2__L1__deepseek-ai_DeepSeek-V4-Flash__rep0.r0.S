.globl nrm2
.type nrm2, @function

.text
nrm2:
    # n in %rdi, x in %rsi
    # returns double in %xmm0

    # Check for small n, handle scalar for n < 8
    xorl %eax, %eax
    vxorpd %ymm0, %ymm0, %ymm0      # sum for vector part
    vxorpd %xmm1, %xmm1, %xmm1      # scalar sum

    cmpq $8, %rdi
    jl .Lscalar_loop

    # Vectorized loop: process 8 doubles at a time
    movq %rdi, %rcx
    shrq $3, %rcx                   # number of 8-element chunks
    movq %rcx, %r8
    shlq $3, %r8                    # bytes for chunked loop
    addq %rsi, %r8                  # end pointer for vector loop

.Lvector_loop:
    vmovupd (%rsi), %ymm2
    vmulpd %ymm2, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $32, %rsi
    cmpq %rsi, %r8
    jne .Lvector_loop

    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, %xmm1

    # Remaining elements
    movq %rdi, %rax
    andq $7, %rax                   # n % 8
    testq %rax, %rax
    jz .Ldone

.Lscalar_loop:
    movsd (%rsi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    addq $8, %rsi
    decq %rax
    jnz .Lscalar_loop

.Ldone:
    vmovsd %xmm1, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
