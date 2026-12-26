.section .text
.global heat3d
.type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# RDI = tsteps, RSI = n, RDX = A, RCX = B

heat3d:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %r15        # r15 = tsteps
    movq    %rsi, %r14        # r14 = n
    movq    %rdx, %r12        # r12 = A base
    movq    %rcx, %r13        # r13 = B base

    # Precompute constants
    vmovsd  .LC0(%rip), %xmm0     # 0.125
    vmovsd  .LC1(%rip), %xmm1     # -2.0
    vbroadcastsd %xmm0, %ymm0     # ymm0 = 0.125
    vbroadcastsd %xmm1, %ymm1     # ymm1 = -2.0

    # Precompute strides (in elements)
    movq    %r14, %rax
    imulq   %r14, %rax            # rax = n * n
    movq    %rax, %r8             # r8 = stride_i = n*n
    movq    %r14, %r9             # r9 = stride_j = n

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
# rdi = src base, rsi = dst base
# r14 = n, r8 = stride_i (n*n), r9 = stride_j (n)
# ymm0 = 0.125, ymm1 = -2.0
# Clobbers: rax, rbx, rcx, rdx, r10, r11, ymm3-ymm15
.L_kernel:
    pushq   %rbp
    movq    %rsp, %rbp

    # Loop bounds: i, j, k from 1 to n-2
    movq    %r14, %rax
    subq    $2, %rax              # rax = n-2
    testq   %rax, %rax
    jle     .L_kernel_end

    # Outer loop: i
    xorq    %rbx, %rbx
    incq    %rbx                  # i = 1
.L_i_loop:
    # Middle loop: j
    xorq    %rcx, %rcx
    incq    %rcx                  # j = 1
.L_j_loop:
    # Base offset for (i, j, 1) in elements
    movq    %rbx, %rdx
    imulq   %r8, %rdx             # i * stride_i
    movq    %rcx, %r10
    imulq   %r9, %r10             # j * stride_j
    addq    %r10, %rdx
    addq    $1, %rdx              # + k (k=1)

    # Address of src[i,j,1] and dst[i,j,1] (byte addresses)
    leaq    (%rdi, %rdx, 8), %r10 # r10 = &src[i,j,1]
    leaq    (%rsi, %rdx, 8), %r11 # r11 = &dst[i,j,1]

    # Neighbor base pointers for i+/-1 (byte addresses)
    # stride_i elements = r8, so stride_i bytes = r8*8
    movq    %r8, %rax
    shlq    $3, %rax              # rax = stride_i * 8
    leaq    (%r10, %rax), %r12    # r12 = src[i+1, j, 1]
    leaq    (%r10, -%rax), %r13   # r13 = src[i-1, j, 1]

    # Precompute stride_j bytes
    movq    %r9, %rax
    shlq    $3, %rax              # rax = stride_j * 8
    movq    %rax, %rbp            # save in rbp (callee-saved, but we are in kernel)
    # rbp = stride_j_bytes

    # Vector loop for k (4 doubles per iteration)
    movq    %r14, %rax            # n
    subq    $2, %rax              # n-2
    sarq    $2, %rax              # (n-2)/4
    jle     .L_k_scalar_loop

    xorq    %rdx, %rdx            # vector index v = 0
.L_k_vector_loop:
    # Load 4 elements for each neighbor
    vmovupd (%r10, %rdx, 8), %ymm3        # center
    vmovupd 8(%r10, %rdx, 8), %ymm4       # k+1
    vmovupd -8(%r10, %rdx, 8), %ymm5      # k-1
    vmovupd (%r10, %rbp, 8), %ymm6        # j+1  (r10 + stride_j_bytes + v*32)
    vmovupd -%rbp(%r10, %rdx, 8), %ymm7   # j-1  (r10 - stride_j_bytes + v*32)
    vmovupd (%r12, %rdx, 8), %ymm8        # i+1
    vmovupd (%r13, %rdx, 8), %ymm9        # i-1

    # x-direction (k): 0.125 * (k+1 - 2*center + k-1)
    vmovapd %ymm3, %ymm10
    vmulpd  %ymm1, %ymm10, %ymm10
    vaddpd  %ymm4, %ymm10, %ymm10
    vaddpd  %ymm5, %ymm10, %ymm10
    vmulpd  %ymm0, %ymm10, %ymm10

    # y-direction (j): 0.125 * (j+1 - 2*center + j-1)
    vmovapd %ymm3, %ymm11
    vmulpd  %ymm1, %ymm11, %ymm11
    vaddpd  %ymm6, %ymm11, %ymm11
    vaddpd  %ymm7, %ymm11, %ymm11
    vmulpd  %ymm0, %ymm11, %ymm11

    # z-direction (i): 0.125 * (i+1 - 2*center + i-1)
    vmovapd %ymm3, %ymm12
    vmulpd  %ymm1, %ymm12, %ymm12
    vaddpd  %ymm8, %ymm12, %ymm12
    vaddpd  %ymm9, %ymm12, %ymm12
    vmulpd  %ymm0, %ymm12, %ymm12

    # Sum directions and add center
    vaddpd  %ymm10, %ymm11, %ymm10
    vaddpd  %ymm12, %ymm10, %ymm10
    vaddpd  %ymm3, %ymm10, %ymm10

    # Store
    vmovupd %ymm10, (%r11, %rdx, 8)

    addq    $4, %rdx
    cmpq    %rax, %rdx
    jl      .L_k_vector_loop

    # Scalar remainder loop for k
    # rdx = number of vectors processed * 4
    movq    %rdx, %rax
    shlq    $2, %rax                # *4
    addq    $1, %rax                # k = 1 + processed
.L_k_scalar_loop:
    cmpq    %r14, %rax
    jge     .L_k_done               # k >= n-1

    # Load scalars
    vmovsd  (%r10, %rax, 8), %xmm3          # center
    vmovsd  8(%r10, %rax, 8), %xmm4         # k+1
    vmovsd  -8(%r10, %rax, 8), %xmm5        # k-1
    vmovsd  (%r10, %rbp, 8), %xmm6          # j+1
    vmovsd  -%rbp(%r10, %rax, 8), %xmm7     # j-1
    vmovsd  (%r12, %rax, 8), %xmm8          # i+1
    vmovsd  (%r13, %rax, 8), %xmm9          # i-1

    # x-direction
    vmovapd %xmm3, %xmm10
    vmulsd  %xmm1, %xmm10, %xmm10
    vaddsd  %xmm4, %xmm10, %xmm10
    vaddsd  %xmm5, %xmm10, %xmm10
    vmulsd  %xmm0, %xmm10, %xmm10

    # y-direction
    vmovapd %xmm3, %xmm11
    vmulsd  %xmm1, %xmm11, %xmm11
    vaddsd  %xmm6, %xmm11, %xmm11
    vaddsd  %xmm7, %xmm11, %xmm11
    vmulsd  %xmm0, %xmm11, %xmm11

    # z-direction
    vmovapd %xmm3, %xmm12
    vmulsd  %xmm1, %xmm12, %xmm12
    vaddsd  %xmm8, %xmm12, %xmm12
    vaddsd  %xmm9, %xmm12, %xmm12
    vmulsd  %xmm0, %xmm12, %xmm12

    # Sum and add center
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

.size heat3d, .-heat3d
