# x86-64 System V
# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# Arguments:
#   %rdi = n
#   %rsi = x1
#   %rdx = x2
#   %rcx = y_1
#   %r8  = y_2
#   %r9  = A
#
# A is n x n row-major.
# x1[i] += dot(A[i,:], y_1)
# x2[i] += dot(A[:,i], y_2)  i.e. sum_j A[j*n+i] * y_2[j]

    .text
    .globl mvt
    .type  mvt, @function

mvt:
    # Save callee-saved registers
    pushq  %rbx
    pushq  %rbp
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15

    # Map arguments to saved registers
    movq   %rdi, %r12   # n
    movq   %rsi, %r13   # x1
    movq   %rdx, %r14   # x2
    movq   %rcx, %r15   # y_1
    movq   %r8,  %rbx   # y_2
    movq   %r9,  %rbp   # A

    # n8 = n * 8 (stride in bytes for column access in A)
    movq   %r12, %rax
    shlq   $3, %rax
    movq   %rax, %r10   # %r10 = n * 8

    # ---------------------------------------------------------------
    # Loop 1: Update x1[i] += dot(A[i,:], y_1)  for i = 0 .. n-1
    # ---------------------------------------------------------------
    xorq   %r11, %r11   # i = 0
    testq  %r12, %r12
    je     .Lloop1_done

.Lloop1_body:
    # Compute row offset: i * n * 8
    movq   %r11, %rax
    imulq  %r12, %rax   # %rax = i * n
    shlq   $3, %rax     # * 8
    leaq   (%rbp,%rax), %rax   # %rax = A + i*n*8  (row pointer pA)

    # pA = %rax, py = %r15 (y_1)
    # Initialize YMM accumulator to 0
    vxorpd %ymm0, %ymm0, %ymm0

    # Main vector loop: process 4 doubles at a time
    movq   %r12, %rcx   # remaining = n
    movq   %r15, %r8    # py = y_1

.Linner1_main:
    cmpq   $4, %rcx
    jl     .Linner1_tail
    vmovupd (%rax), %ymm1
    vmovupd (%r8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq   $32, %rax
    addq   $32, %r8
    subq   $4, %rcx
    jmp    .Linner1_main

.Linner1_tail:
    # Process remaining 0 to 3 elements
    testq  %rcx, %rcx
    je     .Linner1_reduce
    # First element
    vmovsd  (%rax), %xmm1
    vmovsd  (%r8),  %xmm2
    vmulpd  %xmm1, %xmm2, %xmm3
    vaddpd  %xmm3, %xmm0, %xmm0
    decq   %rcx
    jz     .Linner1_reduce
    addq   $8, %rax
    addq   $8, %r8
    # Second element
    vmovsd  (%rax), %xmm1
    vmovsd  (%r8),  %xmm2
    vmulpd  %xmm1, %xmm2, %xmm3
    vaddpd  %xmm3, %xmm0, %xmm0
    decq   %rcx
    jz     .Linner1_reduce
    addq   $8, %rax
    addq   $8, %r8
    # Third element
    vmovsd  (%rax), %xmm1
    vmovsd  (%r8),  %xmm2
    vmulpd  %xmm1, %xmm2, %xmm3
    vaddpd  %xmm3, %xmm0, %xmm0

.Linner1_reduce:
    # Reduce ymm0 (4 doubles) to scalar
    vextractf128 %xmm1, %ymm0, 1
    vaddpd   %xmm1, %xmm0, %xmm0
    # Now %xmm0 has 2 doubles: (d0+d2) and (d1+d3)
    # Add them:
    vmovhlps %xmm1, %xmm0, %xmm1   # %xmm1 = upper double of %xmm0
    vaddpd   %xmm1, %xmm0, %xmm0
    # %xmm0 now has the sum in the low double

    # Add to x1[i]
    movq   %r11, %rax
    shlq   $3, %rax
    leaq   (%r13,%rax), %rax
    vmovsd (%rax), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rax)

    # Next i
    incq   %r11
    cmpq   %r12, %r11
    jl     .Lloop1_body

.Lloop1_done:
    # ---------------------------------------------------------------
    # Loop 2: Update x2[i] += dot(A[:,i], y_2)  for i = 0 .. n-1
    # A[:,i] = A[0*n+i], A[1*n+i], ..., A[(n-1)*n+i]
    # Stride = n*8
    # ---------------------------------------------------------------
    xorq   %r11, %r11   # i = 0
    testq  %r12, %r12
    je     .Lloop2_done

.Lloop2_body:
    # base_A = A + i*8
    movq   %r11, %rax
    shlq   $3, %rax
    leaq   (%rbp,%rax), %rax   # %rax = base_A = A + i*8

    # Initialize scalar accumulator to 0
    vxorpd %xmm0, %xmm0, %xmm0

    movq   %r12, %rcx   # remaining = n
    movq   %rbx, %r8    # py = y_2 current
    xorq   %r9, %r9     # offset = 0
    # stride = n*8
    movq   %r12, %r10
    shlq   $3, %r10     # %r10 = n*8 = stride

.Linner2_main:
    cmpq   $4, %rcx
    jl     .Linner2_tail
    # Process 4 elements at a time
    # Element 0
    vmovsd  (%rax,%r9), %xmm1
    vmovsd  (%r8),      %xmm2
    vmulpd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    addq   %r10, %r9
    addq   $8, %r8
    # Element 1
    vmovsd  (%rax,%r9), %xmm1
    vmovsd  (%r8),      %xmm2
    vmulpd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    addq   %r10, %r9
    addq   $8, %r8
    # Element 2
    vmovsd  (%rax,%r9), %xmm1
    vmovsd  (%r8),      %xmm2
    vmulpd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    addq   %r10, %r9
    addq   $8, %r8
    # Element 3
    vmovsd  (%rax,%r9), %xmm1
    vmovsd  (%r8),      %xmm2
    vmulpd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    addq   %r10, %r9
    addq   $8, %r8
    subq   $4, %rcx
    jmp    .Linner2_main

.Linner2_tail:
    # Process remaining 0 to 3 elements
    testq  %rcx, %rcx
    je     .Linner2_reduce
    # Element 0
    vmovsd  (%rax,%r9), %xmm1
    vmovsd  (%r8),      %xmm2
    vmulpd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    decq   %rcx
    jz     .Linner2_reduce
    addq   %r10, %r9
    addq   $8, %r8
    # Element 1
    vmovsd  (%rax,%r9), %xmm1
    vmovsd  (%r8),      %xmm2
    vmulpd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    decq   %rcx
    jz     .Linner2_reduce
    addq   %r10, %r9
    addq   $8, %r8
    # Element 2
    vmovsd  (%rax,%r9), %xmm1
    vmovsd  (%r8),      %xmm2
    vmulpd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

.Linner2_reduce:
    # %xmm0 has the sum
    # Add to x2[i]
    movq   %r11, %rax
    shlq   $3, %rax
    leaq   (%r14,%rax), %rax
    vmovsd (%rax), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rax)

    incq   %r11
    cmpq   %r12, %r11
    jl     .Lloop2_body

.Lloop2_done:
    # Restore callee-saved registers
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbp
    popq   %rbx
    ret

    .size mvt, .-mvt
