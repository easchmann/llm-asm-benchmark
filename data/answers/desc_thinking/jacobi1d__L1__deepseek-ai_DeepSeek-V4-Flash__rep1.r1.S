.globl jacobi1d
.type jacobi1d, @function

.text

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

# We need callee-saved registers: rbx, rbp, r12, r13, r14, r15
# We'll use:
#   r10 = tsteps (copy)
#   r11 = n      (copy)
#   r12 = A pointer
#   r13 = B pointer
#   r14 = len = n-2
#   r15 = outer loop counter

# For inner loops, we use:
#   rax = source pointer (A for first loop, B for second)
#   rcx = destination pointer (B for first loop, A for second)
#   rdi = inner loop index
#   r8  = len (n-2)
#   r9  = vector count (floor(len/4)*4)

# Constants in .rodata section (aligned to 32 bytes for AVX)

.align 32
.Lone_third:
    .double 0.3333333333333333333333333333
    .double 0.3333333333333333333333333333
    .double 0.3333333333333333333333333333
    .double 0.3333333333333333333333333333

.Lone_third_scalar:
    .double 0.3333333333333333333333333333

.text

jacobi1d:
    # Save callee-saved registers
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Copy arguments
    movq  %rdi, %r10       # r10 = tsteps
    movq  %rsi, %r11       # r11 = n
    movq  %rdx, %r12       # r12 = A
    movq  %rcx, %r13       # r13 = B
    leaq  -2(%r11), %r14   # r14 = len = n-2

    # Outer loop over tsteps
    xorq  %r15, %r15       # r15 = t
.outer_loop:
    cmpq  %r10, %r15
    jge   .finish

    # --- First inner assignment: B[i] = (A[i-1]+A[i]+A[i+1])/3
    movq  %r12, %rax       # rax = &A[0]
    movq  %r13, %rcx       # rcx = &B[0]
    movq  %r14, %r8        # r8 = len
    movq  %r8, %r9
    andq  $-4, %r9         # r9 = floor(len/4)*4
    xorq  %rdi, %rdi       # rdi = i (0-based relative to &A[0])

    # Vector part (4 doubles at a time)
    cmpq  %r9, %rdi
    jge   .scalar1_remainder
.vector1:
    vmovupd (%rax,%rdi,8), %ymm0       # A[i-1] = A[0+rdi]
    vmovupd 8(%rax,%rdi,8), %ymm1      # A[i]   = A[1+rdi]
    vmovupd 16(%rax,%rdi,8), %ymm2     # A[i+1] = A[2+rdi]
    vaddpd %ymm0, %ymm1, %ymm3
    vaddpd %ymm3, %ymm2, %ymm3
    vmulpd .Lone_third(%rip), %ymm3, %ymm4
    vmovupd %ymm4, 8(%rcx,%rdi,8)      # B[i] = B[1+rdi]
    addq   $4, %rdi
    cmpq   %r9, %rdi
    jl     .vector1

.scalar1_remainder:
    cmpq  %r8, %rdi
    jge   .done_first
    movsd  (%rax,%rdi,8), %xmm0
    addsd  8(%rax,%rdi,8), %xmm0
    addsd  16(%rax,%rdi,8), %xmm0
    mulsd  .Lone_third_scalar(%rip), %xmm0
    movsd  %xmm0, 8(%rcx,%rdi,8)
    incq   %rdi
    jmp    .scalar1_remainder
.done_first:

    # --- Second inner assignment: A[i] = (B[i-1]+B[i]+B[i+1])/3
    movq  %r13, %rax       # rax = &B[0]
    movq  %r12, %rcx       # rcx = &A[0]
    movq  %r14, %r8        # r8 = len
    movq  %r8, %r9
    andq  $-4, %r9
    xorq  %rdi, %rdi

    # Vector part
    cmpq  %r9, %rdi
    jge   .scalar2_remainder
.vector2:
    vmovupd (%rax,%rdi,8), %ymm0       # B[i-1]
    vmovupd 8(%rax,%rdi,8), %ymm1      # B[i]
    vmovupd 16(%rax,%rdi,8), %ymm2     # B[i+1]
    vaddpd %ymm0, %ymm1, %ymm3
    vaddpd %ymm3, %ymm2, %ymm3
    vmulpd .Lone_third(%rip), %ymm3, %ymm4
    vmovupd %ymm4, 8(%rcx,%rdi,8)      # A[i]
    addq   $4, %rdi
    cmpq   %r9, %rdi
    jl     .vector2

.scalar2_remainder:
    cmpq  %r8, %rdi
    jge   .done_second
    movsd  (%rax,%rdi,8), %xmm0
    addsd  8(%rax,%rdi,8), %xmm0
    addsd  16(%rax,%rdi,8), %xmm0
    mulsd  .Lone_third_scalar(%rip), %xmm0
    movsd  %xmm0, 8(%rcx,%rdi,8)
    incq   %rdi
    jmp    .scalar2_remainder
.done_second:

    incq   %r15
    jmp    .outer_loop

.finish:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

.section .note.GNU-stack,"",@progbits
