    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

# ----------------------------------------------------------------------
# Constants in .rodata
# ----------------------------------------------------------------------
    .section .rodata
    .align 8
.Lone_third:
    .double 0.3333333333333333

    .text

jacobi1d:
    # Save callee-saved registers we use
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    # (We could use more, but these suffice)

    # Precompute loop counts:
    #   r8  = n-2   (number of interior elements)
    #   r9  = (n-2) / 4   (number of full vector iterations)
    #   r10 = (n-2) % 4   (remaining scalar elements)
    movq    %rsi, %r8
    subq    $2, %r8
    movq    %r8, %r9
    shrq    $2, %r9
    movq    %r8, %r10
    andq    $3, %r10

    # Load 1/3 into ymm7 (and xmm7 low lane)
    leaq    .Lone_third(%rip), %rax
    vbroadcastsd (%rax), %ymm7

    # Outer loop over tsteps
.Louter:
    testq   %rdi, %rdi
    jz      .Ldone

    # --------------------------------------------------------------
    # Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # --------------------------------------------------------------
    # Initialize pointers:
    #   rbx = &A[1], rbp = &B[1]
    leaq    8(%rdx), %rbx
    leaq    8(%rcx), %rbp
    # Vector loop counter in r11
    xorl    %r11d, %r11d

    # If vector count > 0, process 4 doubles at a time
    testq   %r9, %r9
    jz      .Lpass1_tail

.Lpass1_vec:
    vmovupd -8(%rbx), %ymm0   # A[i-1 .. i+2]
    vmovupd  0(%rbx), %ymm1   # A[i   .. i+3]
    vmovupd  8(%rbx), %ymm2   # A[i+1 .. i+4]
    vaddpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm2, %ymm0, %ymm0
    vmulpd   %ymm7, %ymm0, %ymm0
    vmovupd  %ymm0, 0(%rbp)   # B[i .. i+3]
    addq     $32, %rbx
    addq     $32, %rbp
    incq     %r11
    cmpq     %r9, %r11
    jb       .Lpass1_vec

.Lpass1_tail:
    # Scalar tail: process remaining elements (0..3)
    testq   %r10, %r10
    jz      .Lpass1_done

    movq    %r10, %r12        # loop counter for tail
.Lpass1_scalar:
    vmovsd  -8(%rbx), %xmm0   # A[i-1]
    vaddsd   0(%rbx), %xmm0, %xmm0
    vaddsd   8(%rbx), %xmm0, %xmm0
    vmulsd   %xmm7, %xmm0, %xmm0   # multiply by 1/3
    vmovsd   %xmm0, 0(%rbp)   # B[i]
    addq     $8, %rbx
    addq     $8, %rbp
    decq     %r12
    jnz      .Lpass1_scalar

.Lpass1_done:

    # --------------------------------------------------------------
    # Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    # --------------------------------------------------------------
    # Initialize pointers:
    #   rbx = &B[1], rbp = &A[1]
    leaq    8(%rcx), %rbx     # B
    leaq    8(%rdx), %rbp     # A
    xorl    %r11d, %r11d

    testq   %r9, %r9
    jz      .Lpass2_tail

.Lpass2_vec:
    vmovupd -8(%rbx), %ymm0   # B[i-1 .. i+2]
    vmovupd  0(%rbx), %ymm1   # B[i   .. i+3]
    vmovupd  8(%rbx), %ymm2   # B[i+1 .. i+4]
    vaddpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm2, %ymm0, %ymm0
    vmulpd   %ymm7, %ymm0, %ymm0
    vmovupd  %ymm0, 0(%rbp)   # A[i .. i+3]
    addq     $32, %rbx
    addq     $32, %rbp
    incq     %r11
    cmpq     %r9, %r11
    jb       .Lpass2_vec

.Lpass2_tail:
    testq   %r10, %r10
    jz      .Lpass2_done

    movq    %r10, %r12
.Lpass2_scalar:
    vmovsd  -8(%rbx), %xmm0   # B[i-1]
    vaddsd   0(%rbx), %xmm0, %xmm0
    vaddsd   8(%rbx), %xmm0, %xmm0
    vmulsd   %xmm7, %xmm0, %xmm0
    vmovsd   %xmm0, 0(%rbp)   # A[i]
    addq     $8, %rbx
    addq     $8, %rbp
    decq     %r12
    jnz      .Lpass2_scalar

.Lpass2_done:

    # Decrement outer loop counter and repeat
    decq    %rdi
    jmp     .Louter

.Ldone:
    # Restore callee-saved registers
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size jacobi1d, . - jacobi1d
