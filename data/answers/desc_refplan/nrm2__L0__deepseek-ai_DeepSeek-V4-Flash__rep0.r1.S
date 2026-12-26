.globl nrm2
nrm2:
    // System V: n in rdi, x in rsi
    // Return sqrt(sum(x[i]^2)) in xmm0

    // Prepare vector loop count: rax = n & -4
    mov %rdi, %rax
    and $-4, %rax

    // Initialize vector accumulator to zero
    vxorpd %ymm0, %ymm0, %ymm0

    // Vector loop: process 4 doubles at a time
    xor %rcx, %rcx
    test %rax, %rax
    jz .L_scalar_start

.L_vector_loop:
    // Load x[i..i+3]
    vmovupd (%rsi, %rcx, 8), %ymm1
    // Square each element
    vmulpd %ymm1, %ymm1, %ymm1
    // Accumulate
    vaddpd %ymm1, %ymm0, %ymm0
    add $4, %rcx
    cmp %rax, %rcx
    jl .L_vector_loop

    // Reduce ymm0 into xmm0 (scalar accumulation)
    // First extract the high 128 bits BEFORE calling vzeroupper
    vextractf128 $1, %ymm0, %xmm1
    // Now it's safe to zero upper bits
    vzeroupper
    // Add the two halves
    vaddpd %xmm1, %xmm0, %xmm0
    // Now xmm0 has [a+b, c+d]
    vmovhlps %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    jmp .L_scalar_start2

.L_scalar_start:
    // No vector iterations, start with xmm0 = 0
    vxorpd %xmm0, %xmm0, %xmm0

.L_scalar_start2:
    // Scalar tail: i = rcx, n = rdi
    cmp %rdi, %rcx
    jge .L_done

.L_scalar_loop:
    // accumulate x[i]^2
    movsd (%rsi, %rcx, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    cmp %rdi, %rcx
    jl .L_scalar_loop

.L_done:
    // sqrt of scalar result
    sqrtsd %xmm0, %xmm0
    vzeroupper
    ret
