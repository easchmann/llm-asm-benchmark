.section .rodata
.align 8
one_third:
    .double 0.33333333333333333333

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Save callee-saved register rbx
    pushq %rbx

    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    # Compute count = n - 2 (number of interior points)
    movq %rsi, %r8
    subq $2, %r8          # r8 = n-2

    # Load constant 1/3 into ymm3 (broadcast to all 4 lanes)
    vbroadcastsd one_third(%rip), %ymm3

    # Outer loop over tsteps
    testq %rdi, %rdi
    jle  .Lend_tsteps

.Ltsteps_loop:
    # Step 1: B = stencil(A)
    movq %rdx, %r9        # src = A
    movq %rcx, %r10       # dst = B
    movq %r8, %r11        # count
    # Vectorized part (process 4 doubles per iteration)
    movq %r11, %rax
    shrq $2, %rax         # rax = count / 4
    xorq %rbx, %rbx       # index k = 0
    testq %rax, %rax
    jz   .Lstep1_scalar
.Lstep1_vector:
    vmovupd (%r9,%rbx,8), %ymm0
    vmovupd 8(%r9,%rbx,8), %ymm1
    vmovupd 16(%r9,%rbx,8), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, 8(%r10,%rbx,8)
    addq $4, %rbx
    decq %rax
    jnz  .Lstep1_vector
.Lstep1_scalar:
    # Scalar remainder
    cmpq %rbx, %r11
    jge  .Lstep1_done
.Lstep1_scalar_loop:
    vmovsd (%r9,%rbx,8), %xmm0
    vmovsd 8(%r9,%rbx,8), %xmm1
    vmovsd 16(%r9,%rbx,8), %xmm2
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmulsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, 8(%r10,%rbx,8)
    incq %rbx
    cmpq %rbx, %r11
    jl   .Lstep1_scalar_loop
.Lstep1_done:

    # Step 2: A = stencil(B)
    movq %rcx, %r9        # src = B
    movq %rdx, %r10       # dst = A
    movq %r8, %r11        # count
    movq %r11, %rax
    shrq $2, %rax
    xorq %rbx, %rbx       # reset index k = 0
    testq %rax, %rax
    jz   .Lstep2_scalar
.Lstep2_vector:
    vmovupd (%r9,%rbx,8), %ymm0
    vmovupd 8(%r9,%rbx,8), %ymm1
    vmovupd 16(%r9,%rbx,8), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, 8(%r10,%rbx,8)
    addq $4, %rbx
    decq %rax
    jnz  .Lstep2_vector
.Lstep2_scalar:
    cmpq %rbx, %r11
    jge  .Lstep2_done
.Lstep2_scalar_loop:
    vmovsd (%r9,%rbx,8), %xmm0
    vmovsd 8(%r9,%rbx,8), %xmm1
    vmovsd 16(%r9,%rbx,8), %xmm2
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmulsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, 8(%r10,%rbx,8)
    incq %rbx
    cmpq %rbx, %r11
    jl   .Lstep2_scalar_loop
.Lstep2_done:

    # Next time step
    decq %rdi
    jne  .Ltsteps_loop

.Lend_tsteps:
    # Clean up upper YMM state to avoid SSE transition penalties
    vzeroupper
    popq %rbx
    ret

.size jacobi1d, .-jacobi1d
