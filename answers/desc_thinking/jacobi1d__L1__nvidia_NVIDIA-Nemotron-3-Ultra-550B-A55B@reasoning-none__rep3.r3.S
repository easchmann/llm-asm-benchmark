.section .rodata
.align 32
c_one_third:
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333

.text
.align 16
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Arguments:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B

    # Save callee-saved registers we will clobber
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move args to callee-saved registers
    movq %rdi, %r12    # tsteps
    movq %rsi, %r13    # n
    movq %rdx, %r14    # A
    movq %rcx, %r15    # B

    # Check for AVX2 support (CPUID leaf 7, subleaf 0, EBX bit 5)
    # CPUID clobbers %rax, %rbx, %rcx, %rdx. %rbx is already saved.
    movl $7, %eax
    xorl %ecx, %ecx
    cpuid
    andl $0x20, %ebx        # AVX2 bit (bit 5 of EBX)
    jz .no_avx2

    # AVX2 path
    vmovapd c_one_third(%rip), %ymm0
    leaq -1(%r13), %rax      # %rax = n-1 (loop bound: i < n-1)
    testq %r12, %r12
    jz .Lend_avx2

.Ltsteps_loop_avx2:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movq $1, %rdx           # i = 1
    cmpq %rax, %rdx
    jge .Lafter_B_avx2

.LB_loop_avx2:
    # Check if we can use vectorized loop (need 4 elements remaining: i <= n-4)
    movq %r13, %rbx
    subq %rdx, %rbx         # n - i
    cmpq $4, %rbx
    jl .LB_scalar_avx2

    # Vectorized: process 4 doubles
    vmovupd (%r14,%rdx,8), %ymm1          # A[i]
    vmovupd -8(%r14,%rdx,8), %ymm2        # A[i-1]
    vmovupd 8(%r14,%rdx,8), %ymm3         # A[i+1]
    vaddpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm3, %ymm2, %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r15,%rdx,8)          # B[i]
    addq $4, %rdx
    cmpq %rax, %rdx
    jl .LB_loop_avx2

.LB_scalar_avx2:
    # Scalar cleanup for B
    vmovsd -8(%r14,%rdx,8), %xmm1
    vaddsd (%r14,%rdx,8), %xmm1, %xmm1
    vaddsd 8(%r14,%rdx,8), %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r15,%rdx,8)
    incq %rdx
    cmpq %rax, %rdx
    jl .LB_scalar_avx2

.Lafter_B_avx2:
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    movq $1, %rdx           # i = 1
    cmpq %rax, %rdx
    jge .Lafter_A_avx2

.LA_loop_avx2:
    movq %r13, %rbx
    subq %rdx, %rbx         # n - i
    cmpq $4, %rbx
    jl .LA_scalar_avx2

    vmovupd (%r15,%rdx,8), %ymm1          # B[i]
    vmovupd -8(%r15,%rdx,8), %ymm2        # B[i-1]
    vmovupd 8(%r15,%rdx,8), %ymm3         # B[i+1]
    vaddpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm3, %ymm2, %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rdx,8)          # A[i]
    addq $4, %rdx
    cmpq %rax, %rdx
    jl .LA_loop_avx2

.LA_scalar_avx2:
    # Scalar cleanup for A
    vmovsd -8(%r15,%rdx,8), %xmm1
    vaddsd (%r15,%rdx,8), %xmm1, %xmm1
    vaddsd 8(%r15,%rdx,8), %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r14,%rdx,8)
    incq %rdx
    cmpq %rax, %rdx
    jl .LA_scalar_avx2

.Lafter_A_avx2:
    decq %r12
    jnz .Ltsteps_loop_avx2

.Lend_avx2:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.no_avx2:
    # SSE2 path
    vmovsd c_one_third(%rip), %xmm0
    leaq -1(%r13), %rax      # %rax = n-1
    testq %r12, %r12
    jz .Lend_sse2

.Ltsteps_loop_sse2:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movq $1, %rdx
    cmpq %rax, %rdx
    jge .Lafter_B_sse2

.LB_loop_sse2:
    vmovsd -8(%r14,%rdx,8), %xmm1
    vaddsd (%r14,%rdx,8), %xmm1, %xmm1
    vaddsd 8(%r14,%rdx,8), %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r15,%rdx,8)
    incq %rdx
    cmpq %rax, %rdx
    jl .LB_loop_sse2

.Lafter_B_sse2:
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    movq $1, %rdx
    cmpq %rax, %rdx
    jge .Lafter_A_sse2

.LA_loop_sse2:
    vmovsd -8(%r15,%rdx,8), %xmm1
    vaddsd (%r15,%rdx,8), %xmm1, %xmm1
    vaddsd 8(%r15,%rdx,8), %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r14,%rdx,8)
    incq %rdx
    cmpq %rax, %rdx
    jl .LA_loop_sse2

.Lafter_A_sse2:
    decq %r12
    jnz .Ltsteps_loop_sse2

.Lend_sse2:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size jacobi1d, .-jacobi1d
