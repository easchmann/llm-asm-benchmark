.globl jacobi1d
.section .text

# void jacobi1d(long tsteps, long n, double *A, double *B)
# Arguments:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

# The function computes:
#   for (long t = 0; t < tsteps; t++) {
#       for (long i = 1; i < n-1; i++)
#           B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
#       for (long i = 1; i < n-1; i++)
#           A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
#   }

# Registers:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B
#   r8  = step counter (t)
#   r9  = loop index (i)
#   r10 = n-2 (maximum i)
#   r11 = vector position
#   xmm0 = 1/3.0 broadcast to 4 doubles

jacobi1d:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp          # align stack

    movq  %rdi, %r13        # tsteps
    movq  %rsi, %r14        # n
    movq  %rdx, %r15        # A
    movq  %rcx, %rbx        # B

    # Load 1/3.0 into xmm0 and broadcast to ymm0
    movsd .L_third(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xorl  %r8d, %r8d        # t = 0

.L_step_loop:
    cmpq  %r13, %r8
    jge   .L_done

    # === First inner loop: B[i] = (A[i-1]+A[i]+A[i+1])/3.0 ===
    movq  $1, %r9
    movq  %r14, %rax
    subq  $2, %rax          # n-2
    movq  %rax, %r10        # max i

    # Process vector 4 elements at a time
    movq  %r9, %r11         # vector start = 1

    cmpq  $4, %r10
    jl    .L_first_scalar   # if n-2 < 4, go scalar

.L_first_vector:
    leaq  3(%r11), %r12
    cmpq  %r10, %r12
    jg    .L_first_scalar

    # Compute B[i..i+3]
    # Load A[i-1]
    leaq  -1(%r11), %r12
    leaq  (%r15,%r12,8), %rdi
    vmovupd (%rdi), %ymm1

    # Load A[i]
    leaq  (%r15,%r11,8), %rdi
    vmovupd (%rdi), %ymm2

    # Load A[i+1]
    leaq  1(%r11), %r12
    leaq  (%r15,%r12,8), %rdi
    vmovupd (%rdi), %ymm3

    vaddpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmulpd %ymm0, %ymm4, %ymm4

    # Store B[i]
    leaq  (%rbx,%r11,8), %rdi
    vmovupd %ymm4, (%rdi)

    addq  $4, %r11
    jmp   .L_first_vector

.L_first_scalar:
    movq  %r11, %r9
.L_first_scalar_loop:
    cmpq  %r10, %r9
    jg    .L_second_loop_start

    # B[i] = (A[i-1]+A[i]+A[i+1])/3.0
    leaq  -1(%r9), %r12
    leaq  (%r15,%r12,8), %rdi
    movsd (%rdi), %xmm1

    leaq  (%r15,%r9,8), %rdi
    movsd (%rdi), %xmm2

    leaq  1(%r9), %r12
    leaq  (%r15,%r12,8), %rdi
    movsd (%rdi), %xmm3

    addsd %xmm1, %xmm2
    addsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2

    leaq  (%rbx,%r9,8), %rdi
    movsd %xmm2, (%rdi)

    incq  %r9
    jmp   .L_first_scalar_loop

.L_second_loop_start:
    # === Second inner loop: A[i] = (B[i-1]+B[i]+B[i+1])/3.0 ===
    movq  $1, %r9
    movq  %r14, %rax
    subq  $2, %rax
    movq  %rax, %r10

    movq  %r9, %r11

    cmpq  $4, %r10
    jl    .L_second_scalar

.L_second_vector:
    leaq  3(%r11), %r12
    cmpq  %r10, %r12
    jg    .L_second_scalar

    # Load B[i-1]
    leaq  -1(%r11), %r12
    leaq  (%rbx,%r12,8), %rdi
    vmovupd (%rdi), %ymm1

    # Load B[i]
    leaq  (%rbx,%r11,8), %rdi
    vmovupd (%rdi), %ymm2

    # Load B[i+1]
    leaq  1(%r11), %r12
    leaq  (%rbx,%r12,8), %rdi
    vmovupd (%rdi), %ymm3

    vaddpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmulpd %ymm0, %ymm4, %ymm4

    # Store A[i]
    leaq  (%r15,%r11,8), %rdi
    vmovupd %ymm4, (%rdi)

    addq  $4, %r11
    jmp   .L_second_vector

.L_second_scalar:
    movq  %r11, %r9
.L_second_scalar_loop:
    cmpq  %r10, %r9
    jg    .L_end_inner

    # A[i] = (B[i-1]+B[i]+B[i+1])/3.0
    leaq  -1(%r9), %r12
    leaq  (%rbx,%r12,8), %rdi
    movsd (%rdi), %xmm1

    leaq  (%rbx,%r9,8), %rdi
    movsd (%rdi), %xmm2

    leaq  1(%r9), %r12
    leaq  (%rbx,%r12,8), %rdi
    movsd (%rdi), %xmm3

    addsd %xmm1, %xmm2
    addsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2

    leaq  (%r15,%r9,8), %rdi
    movsd %xmm2, (%rdi)

    incq  %r9
    jmp   .L_second_scalar_loop

.L_end_inner:
    incq  %r8
    jmp   .L_step_loop

.L_done:
    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

.section .rodata
.align 8
.L_third:
    .double 0.333333333333333333333333
