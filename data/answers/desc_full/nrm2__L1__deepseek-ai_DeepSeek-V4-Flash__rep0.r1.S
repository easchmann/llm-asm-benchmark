.globl nrm2
.type nrm2, @function

.text
nrm2:
    # n in %rdi, x in %rsi
    # returns double in %xmm0

    # Handle small n with scalar code
    cmpq $8, %rdi
    jl .Lscalar_path

    # Vectorized loop: process 8 doubles at a time
    vxorpd %ymm0, %ymm0, %ymm0      # vector accumulator
    vxorpd %xmm1, %xmm1, %xmm1      # scalar accumulator for remainder

    movq %rdi, %rcx
    shrq $3, %rcx                   # number of 8-element chunks
    movq %rcx, %r8
    shlq $3, %r8                    # 8 * chunks (in doubles)
    leaq (%rsi,%r8,8), %r8          # end pointer for vector loop (8 bytes per double)

.Lvector_loop:
    vmovupd (%rsi), %ymm2
    vmulpd %ymm2, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $32, %rsi
    cmpq %rsi, %r8
    jne .Lvector_loop

    # Horizontal sum of ymm0 into xmm1 (scalar)
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovapd %xmm0, %xmm1

    # Handle remainder (n % 8)
    movq %rdi, %rax
    andq $7, %rax
    testq %rax, %rax
    jz .Ldone

.Lscalar_remainder:
    movsd (%rsi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    addq $8, %rsi
    decq %rax
    jnz .Lscalar_remainder
    jmp .Ldone

.Lscalar_path:
    # Pure scalar for n < 8
    vxorpd %xmm1, %xmm1, %xmm1
    movq %rdi, %rax
.Lscalar_loop:
    movsd (%rsi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    addq $8, %rsi
    decq %rax
    jnz .Lscalar_loop

.Ldone:
    # sqrt result in %xmm1, move to %xmm0 and compute sqrt
    vsqrtsd %xmm1, %xmm1, %xmm0
    ret

.size nrm2, .-nrm2
