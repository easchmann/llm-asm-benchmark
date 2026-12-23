.section .text
.global heat3d
.type heat3d, @function

# Function signature:
# void heat3d(long tsteps, long n, double *A, double *B)
# Registers: RDI = tsteps, RSI = n, RDX = A, RCX = B

heat3d:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers for preservation across loops
    movq    %rdi, %r15        # r15 = tsteps
    movq    %rsi, %r14        # r14 = n
    movq    %rdx, %r12        # r12 = A base
    movq    %rcx, %r13        # r13 = B base

    # Precompute constants
    vmovsd  .LC0(%rip), %xmm0     # 0.125
    vmovsd  .LC1(%rip), %xmm1     # -2.0
    vmovsd  .LC2(%rip), %xmm2     # 1.0
    vbroadcastsd %xmm0, %ymm0     # ymm0 = 0.125
    vbroadcastsd %xmm1, %ymm1     # ymm1 = -2.0
    vbroadcastsd %xmm2, %ymm2     # ymm2 = 1.0

    # Precompute strides
    movq    %r14, %rax
    imulq   %r14, %rax            # rax = n * n
    movq    %rax, %r8             # r8 = stride_i = n*n
    movq    %r14, %r9             # r9 = stride_j = n
    # stride_k = 1 (implicit)

.L_tsteps_loop:
    # --- First kernel: A -> B ---
    movq    %r12, %rdi            # rdi = src (A)
    movq    %r13, %rsi            # rsi = dst (B)
    call    .L_kernel

    # --- Second kernel: B -> A ---
    movq    %r13, %rdi            # rdi = src (B)
    movq    %r12, %rsi            # rsi = dst (A)
    call    .L_kernel

    decq    %r15
    jnz     .L_tsteps_loop

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# .L_kernel(void *src, void *dst)
# Computes one 3D stencil step for interior points.
# Uses registers:
#   rdi = src base, rsi = dst base
#   r14 = n, r8 = stride_i (n*n), r9 = stride_j (n)
#   ymm0 = 0.125, ymm1 = -2.0, ymm2 = 1.0
# Clobbers: rax, rbx, rcx, rdx, r10, r11, ymm3-ymm15
.L_kernel:
    pushq   %rbp
    movq    %rsp, %rbp

    # Loop bounds: i, j, k from 1 to n-2
    movq    %r14, %rax
    subq    $2, %rax              # rax = n-2 (trip count for inner loops)
    testq   %rax, %rax
    jle     .L_kernel_end         # if n < 3, nothing to do (though n>=3 guaranteed)

    # Outer loop: i
    xorq    %rbx, %rbx            # i = 0
    incq    %rbx                  # i = 1
.L_i_loop:
    # Middle loop: j
    xorq    %rcx, %rcx            # j = 0
    incq    %rcx                  # j = 1
.L_j_loop:
    # Inner loop: k (vectorized by 4)
    # Base offset for (i, j, 1)
    movq    %rbx, %rdx
    imulq   %r8, %rdx             # i * stride_i
    movq    %rcx, %r10
    imulq   %r9, %r10             # j * stride_j
    addq    %r10, %rdx
    addq    $1, %rdx              # + k (k=1)
    # Address of src[i,j,1] and dst[i,j,1]
    leaq    (%rdi, %rdx, 8), %r10 # r10 = &src[i,j,1]
    leaq    (%rsi, %rdx, 8), %r11 # r11 = &dst[i,j,1]

    # Pre-load ymm registers for neighbors that are constant across k-vector
    # src[i-1, j, k] and src[i+1, j, k]
    movq    %rbx, %rax
    decq    %rax                  # i-1
    imulq   %r8, %rax
    addq    %r10, %rax            # r10 has i*si + j*sj + 1, but we need (i-1)*si + j*sj + k
    # Better: compute base for (i-1,j,1) and (i+1,j,1)
    leaq    -8(%r10, %r8, 8), %r8  # This modifies r8! Bad.
    # Use different registers for neighbor pointers.
    # r10 = src[i,j,1], r11 = dst[i,j,1]
    # r12 = src[i-1,j,1], r13 = src[i+1,j,1], r14 = n (saved), r15 = tsteps (saved)
    # We have r12, r13, r14, r15 callee-saved. r14, r15 used globally.
    # In kernel, we can use r12, r13 as temporaries.
    leaq    (%r10, %r8, 8), %r12   # r12 = src[i+1, j, 1]  (r8 is stride_i in elements)
    leaq    (%r10, %r8, -8), %r13  # r13 = src[i-1, j, 1]  (r8 * 8 = stride_i bytes)
    # Wait: r10 = src + (i*si + j*sj + 1)*8.
    # src[i+1,j,k] = src + ((i+1)*si + j*sj + k)*8 = r10 + si*8.
    # So r12 = r10 + r8*8. r13 = r10 - r8*8.
    # r8 holds stride_i (elements). r8*8 is stride_i bytes.
    # r9 holds stride_j (elements).

    # Vector loop for k
    movq    %r14, %rax            # n
    subq    $2, %rax              # n-2
    subq    $3, %rax              # n-5, for 4-element steps
    sarq    $2, %rax              # (n-5)/4, number of full vectors
    jle     .L_k_scalar_loop      # if n < 6, no full vectors

    xorq    %rbp, %rbp            # vector index v = 0
.L_k_vector_loop:
    # Load 4 elements for each neighbor
    # Center: src[i, j, k] at r10 + v*32
    vmovupd (%r10, %rbp, 8), %ymm3        # center
    # k+1: r10 + 8 + v*32
    vmovupd 8(%r10, %rbp, 8), %ymm4       # k+1
    # k-1: r10 - 8 + v*32
    vmovupd -8(%r10, %rbp, 8), %ymm5      # k-1
    # j+1: r10 + r9*8 + v*32
    vmovupd (%r10, %r9, 8, %rbp, 8), %ymm6 # j+1 (r9*8 is stride_j bytes)
    # j-1: r10 - r9*8 + v*32
    vmovupd (%r10, %r9, -8, %rbp, 8), %ymm7 # j-1
    # i+1: r12 + v*32
    vmovupd (%r12, %rbp, 8), %ymm8        # i+1
    # i-1: r13 + v*32
    vmovupd (%r13, %rbp, 8), %ymm9        # i-1

    # Compute x-direction (k): 0.125 * (k+1 - 2*center + k-1)
    vmovapd %ymm3, %ymm10       # center
    vmulpd  %ymm1, %ymm10, %ymm10   # -2.0 * center
    vaddpd  %ymm4, %ymm10, %ymm10   # + (k+1)
    vaddpd  %ymm5, %ymm10, %ymm10   # + (k-1)
    vmulpd  %ymm0, %ymm10, %ymm10   # * 0.125

    # Compute y-direction (j): 0.125 * (j+1 - 2*center + j-1)
    vmovapd %ymm3, %ymm11
    vmulpd  %ymm1, %ymm11, %ymm11
    vaddpd  %ymm6, %ymm11, %ymm11
    vaddpd  %ymm7, %ymm11, %ymm11
    vmulpd  %ymm0, %ymm11, %ymm11

    # Compute z-direction (i): 0.125 * (i+1 - 2*center + i-1)
    vmovapd %ymm3, %ymm12
    vmulpd  %ymm1, %ymm12, %ymm12
    vaddpd  %ymm8, %ymm12, %ymm12
    vaddpd  %ymm9, %ymm12, %ymm12
    vmulpd  %ymm0, %ymm12, %ymm12

    # Sum directions and add center
    vaddpd  %ymm10, %ymm11, %ymm10
    vaddpd  %ymm12, %ymm10, %ymm10
    vaddpd  %ymm3, %ymm10, %ymm10   # + center

    # Store to dst
    vmovupd %ymm10, (%r11, %rbp, 8)

    addq    $4, %rbp                # next vector (4 elements)
    cmpq    %rax, %rbp
    jl      .L_k_vector_loop

    # Scalar remainder loop for k
    # rbp = number of vectors processed * 4
    movq    %rbp, %rax
    imulq   $4, %rax                # elements processed
    addq    $1, %rax                # k starts at 1, so k = 1 + processed
.L_k_scalar_loop:
    cmpq    %r14, %rax
    jge     .L_k_done               # k >= n-1 (since k < n-1)

    # Load scalars
    vmovsd  (%r10, %rax, 8), %xmm3      # center
    vmovsd  8(%r10, %rax, 8), %xmm4     # k+1
    vmovsd  -8(%r10, %rax, 8), %xmm5    # k-1
    vmovsd  (%r10, %r9, 8, %rax, 8), %xmm6 # j+1
    vmovsd  (%r10, %r9, -8, %rax, 8), %xmm7 # j-1
    vmovsd  (%r12, %rax, 8), %xmm8      # i+1
    vmovsd  (%r13, %rax, 8), %xmm9      # i-1

    # Compute
    vmovapd %xmm3, %xmm10
    vmulsd  %xmm1, %xmm10, %xmm10
    vaddsd  %xmm4, %xmm10, %xmm10
    vaddsd  %xmm5, %xmm10, %xmm10
    vmulsd  %xmm0, %xmm10, %xmm10

    vmovapd %xmm3, %xmm11
    vmulsd  %xmm1, %xmm11, %xmm11
    vaddsd  %xmm6, %xmm11, %xmm11
    vaddsd  %xmm7, %xmm11, %xmm11
    vmulsd  %xmm0, %xmm11, %xmm11

    vmovapd %xmm3, %xmm12
    vmulsd  %xmm1, %xmm12, %xmm12
    vaddsd  %xmm8, %xmm12, %xmm12
    vaddsd  %xmm9, %xmm12, %xmm12
    vmulsd  %xmm0, %xmm12, %xmm12

    vaddsd  %xmm10, %xmm11, %xmm10
    vaddsd  %xmm12, %xmm10, %xmm10
    vaddsd  %xmm3, %xmm10, %xmm10

    vmovsd  %xmm10, (%r11, %rax, 8)

    incq    %rax
    jmp     .L_k_scalar_loop

.L_k_done:
    incq    %rcx                # j++
    cmpq    %r14, %rcx
    jl      .L_j_loop           # j < n-1

    incq    %rbx                # i++
    cmpq    %r14, %rbx
    jl      .L_i_loop           # i < n-1

.L_kernel_end:
    popq    %rbp
    ret

.section .rodata
.align 16
.LC0: .double 0.125
.LC1: .double -2.0
.LC2: .double 1.0

.size heat3d, .-heat3d
