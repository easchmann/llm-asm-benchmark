    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Keep parameters in callee-saved registers for outer loop
    movq %rdi, %r12          # tsteps
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # B

    # Constants
    movsd .Lthree(%rip), %xmm15   # 3.0 for scalar division
    vbroadcastsd .Lthree(%rip), %ymm14  # all 3.0 for vector division

    # Process tsteps iterations
    xorl %ebx, %ebx          # t = 0
.Lt_loop:
    cmpq %r12, %rbx
    jge .Ldone

    # First pass: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # Handle interior elements 1..n-2
    movq $1, %rax            # i = 1
    leaq -1(%r13), %rcx      # n-1 (exclusive upper bound for i)

    # Vector loop: process 4 elements at a time
    # Number of elements to process: n-2 (for i=1 to n-2 inclusive)
    movq %r13, %r8
    subq $2, %r8             # n-2 (last interior index)
    movq %r8, %r9
    subq %rax, %r9           # number of interior elements (n-3)
    addq $1, %r9             # n-2 total elements to process
    movq %r9, %r10
    shrq $2, %r10            # vector iterations (4 at a time)
    testq %r10, %r10
    jz .Lscalar1

    # Vector loop for B
.Lvec1:
    vmovupd (%r14,%rax,8), %ymm0        # A[i]
    vmovupd -1(%r14,%rax,8), %ymm1      # A[i-1]
    vmovupd 1(%r14,%rax,8), %ymm2       # A[i+1]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%rax,8)        # B[i]
    addq $4, %rax
    decq %r10
    jnz .Lvec1

    # Scalar tail for B
.Lscalar1:
    cmpq %rcx, %rax
    jge .Lfirst_done
.Lscalar1_loop:
    vmovsd (%r14,%rax,8), %xmm0        # A[i]
    vmovsd -1(%r14,%rax,8), %xmm1      # A[i-1]
    vmovsd 1(%r14,%rax,8), %xmm2       # A[i+1]
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vdivsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r15,%rax,8)        # B[i]
    incq %rax
    cmpq %rcx, %rax
    jl .Lscalar1_loop

.Lfirst_done:

    # Second pass: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    movq $1, %rax            # i = 1

    # Vector loop for A - same count as B
    movq %r9, %r10
    shrq $2, %r10            # vector iterations
    testq %r10, %r10
    jz .Lscalar2

.Lvec2:
    vmovupd (%r15,%rax,8), %ymm0        # B[i]
    vmovupd -1(%r15,%rax,8), %ymm1      # B[i-1]
    vmovupd 1(%r15,%rax,8), %ymm2       # B[i+1]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rax,8)        # A[i]
    addq $4, %rax
    decq %r10
    jnz .Lvec2

    # Scalar tail for A
.Lscalar2:
    cmpq %rcx, %rax
    jge .Lsecond_done
.Lscalar2_loop:
    vmovsd (%r15,%rax,8), %xmm0        # B[i]
    vmovsd -1(%r15,%rax,8), %xmm1      # B[i-1]
    vmovsd 1(%r15,%rax,8), %xmm2       # B[i+1]
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vdivsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r14,%rax,8)        # A[i]
    incq %rax
    cmpq %rcx, %rax
    jl .Lscalar2_loop

.Lsecond_done:
    incq %rbx                # t++
    jmp .Lt_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.Lend_jacobi1d:
    .size jacobi1d, .Lend_jacobi1d - jacobi1d

    .section .rodata
    .align 8
.Lthree:
    .double 3.0
