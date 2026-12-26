.section .rodata
.align 32
third_vec:
    .double 0.33333333333333333333, 0.33333333333333333333
    .double 0.33333333333333333333, 0.33333333333333333333

.text
.align 16
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B

    movq    %rdi, %rbx        # tsteps counter
    movq    %rsi, %r12        # n
    movq    %rdx, %r13        # A
    movq    %rcx, %r14        # B

    movq    %r12, %r15
    decq    %r15
    decq    %r15              # r15 = n-2 (interior count)

    vmovapd third_vec(%rip), %ymm15  # Load 1/3

.outer_loop:
    testq   %rbx, %rbx
    jz      .end_loop

    # Vectorized Loop: process 4 doubles per iteration
    movq    %r15, %rax
    shrq    $2, %rax           # rax = (n-2) / 4
    testq   %rax, %rax
    jz      .scalar_loop_start

    xorq    %r11, %r11         # index i = 0

.vec_loop:
    # Load A[i], A[i+1], A[i+2], A[i+3] -> ymm0 (center)
    vmovupd (%r13,%r11,8), %ymm0
    # Load A[i-1], A[i], A[i+1], A[i+2] -> ymm1 (left)
    vmovupd -8(%r13,%r11,8), %ymm1
    # Load A[i+1], A[i+2], A[i+3], A[i+4] -> ymm2 (right)
    vmovupd 8(%r13,%r11,8), %ymm2

    # sum = left + center
    vaddpd  %ymm0, %ymm1, %ymm1
    # sum += right
    vaddpd  %ymm2, %ymm1, %ymm1
    # sum *= 1/3
    vmulpd  %ymm15, %ymm1, %ymm1

    # Store to B
    vmovupd %ymm1, (%r14,%r11,8)

    addq    $4, %r11
    decq    %rax
    jnz     .vec_loop

.scalar_loop_start:
    # Scalar remainder loop
    movq    %r15, %rax
    andq    $3, %rax           # remainder count
    testq   %rax, %rax
    jz      .swap_pointers

    leaq    (%r13,%r11,8), %r8  # r8 = &A[i]
    leaq    (%r14,%r11,8), %r9  # r9 = &B[i]

.scalar_loop:
    vmovsd  (%r8), %xmm0       # center
    vmovsd  -8(%r8), %xmm1     # left
    vmovsd  8(%r8), %xmm2      # right

    vaddsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1

    vmovsd  %xmm1, (%r9)

    addq    $8, %r8
    addq    $8, %r9
    decq    %rax
    jnz     .scalar_loop

.swap_pointers:
    # Swap A and B pointers for the next iteration's read/write roles
    # Current step: read A (%r13) -> write B (%r14)
    # Next step:  read B (%r14) -> write A (%r13)
    movq    %r13, %r10
    movq    %r14, %r13
    movq    %r10, %r14

    decq    %rbx
    jnz     .outer_loop

.end_loop:
    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size jacobi1d, .-jacobi1d
