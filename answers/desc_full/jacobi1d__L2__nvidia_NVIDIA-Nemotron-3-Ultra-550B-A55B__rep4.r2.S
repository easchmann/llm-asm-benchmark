.section .rodata
.align 8
one_third:
    .quad 0x3fd5555555555555   # 1.0/3.0 as a double

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Prologue: save callee-saved register
    pushq   %rbx
    vzeroupper                   # Ensure clean AVX/SSE state

    # Arguments (System V AMD64):
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B

    # Compute interior count = n - 2
    movq    %rsi, %r8
    subq    $2, %r8              # %r8 = n-2 (number of interior points)

    # Load constant 1/3 into %ymm3 (broadcast to all 4 lanes)
    movabsq $0x3fd5555555555555, %rax
    vmovq   %rax, %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Early exit if tsteps <= 0 (though problem guarantees tsteps >= 1)
    testq   %rdi, %rdi
    jle     .Lend

.Ltsteps_loop:
    # ---------------------------------------------------------
    # Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i = 1..n-2
    # ---------------------------------------------------------
    movq    %rdx, %r9            # %r9 = src (A)
    movq    %rcx, %r10           # %r10 = dst (B)
    movq    %r8, %r11            # %r11 = count (n-2)

    # Vectorized part: process 4 interior points per iteration
    movq    %r11, %rax
    shrq    $2, %rax             # %rax = count / 4
    xorq    %rbx, %rbx           # %rbx = k = 0 (index into interior points)
    testq   %rax, %rax
    jz      .Lstep1_scalar

.Lstep1_vector:
    # Load three overlapping vectors:
    #   ymm0 = A[k]   .. A[k+3]
    #   ymm1 = A[k+1] .. A[k+4]
    #   ymm2 = A[k+2] .. A[k+5]
    vmovupd (%r9,%rbx,8), %ymm0
    vmovupd 8(%r9,%rbx,8), %ymm1
    vmovupd 16(%r9,%rbx,8), %ymm2

    # Sum: ymm0 = ymm0 + ymm1 + ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0

    # Multiply by 1/3
    vmulpd  %ymm3, %ymm0, %ymm0

    # Store to B[k+1] .. B[k+4]
    vmovupd %ymm0, 8(%r10,%rbx,8)

    addq    $4, %rbx
    decq    %rax
    jnz     .Lstep1_vector

.Lstep1_scalar:
    # Scalar remainder loop
    cmpq    %rbx, %r11
    jge     .Lstep1_done
.Lstep1_scalar_loop:
    vmovsd  (%r9,%rbx,8), %xmm0
    vmovsd  8(%r9,%rbx,8), %xmm1
    vmovsd  16(%r9,%rbx,8), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%r10,%rbx,8)
    incq    %rbx
    cmpq    %rbx, %r11
    jl      .Lstep1_scalar_loop
.Lstep1_done:

    # ---------------------------------------------------------
    # Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i = 1..n-2
    # ---------------------------------------------------------
    movq    %rcx, %r9            # %r9 = src (B)
    movq    %rdx, %r10           # %r10 = dst (A)
    movq    %r8, %r11            # %r11 = count (n-2)

    movq    %r11, %rax
    shrq    $2, %rax
    xorq    %rbx, %rbx           # reset k = 0
    testq   %rax, %rax
    jz      .Lstep2_scalar

.Lstep2_vector:
    vmovupd (%r9,%rbx,8), %ymm0
    vmovupd 8(%r9,%rbx,8), %ymm1
    vmovupd 16(%r9,%rbx,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, 8(%r10,%rbx,8)
    addq    $4, %rbx
    decq    %rax
    jnz     .Lstep2_vector

.Lstep2_scalar:
    cmpq    %rbx, %r11
    jge     .Lstep2_done
.Lstep2_scalar_loop:
    vmovsd  (%r9,%rbx,8), %xmm0
    vmovsd  8(%r9,%rbx,8), %xmm1
    vmovsd  16(%r9,%rbx,8), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%r10,%rbx,8)
    incq    %rbx
    cmpq    %rbx, %r11
    jl      .Lstep2_scalar_loop
.Lstep2_done:

    # Next time step
    decq    %rdi
    jne     .Ltsteps_loop

.Lend:
    vzeroupper
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d
