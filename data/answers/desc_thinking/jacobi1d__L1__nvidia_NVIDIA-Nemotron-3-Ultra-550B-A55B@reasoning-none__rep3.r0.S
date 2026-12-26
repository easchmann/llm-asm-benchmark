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
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B

    # Check for AVX2 support
    movl $7, %eax
    cpuid
    andl $0x20, %ebx        # AVX2 bit (bit 5 of EBX)
    jz .no_avx2

    # AVX2 path
    movq %rdi, %r8          # %r8 = tsteps
    movq %rsi, %r9          # %r9 = n
    movq %rdx, %r10         # %r10 = A
    movq %rcx, %r11         # %r11 = B

    vmovapd c_one_third(%rip), %ymm0
    leaq -1(%r9), %rax      # %rax = n-1 (loop bound for i < n-1)
    testq %r8, %r8
    jz .Lend_avx2

.Ltsteps_loop_avx2:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movq $1, %rdx           # i = 1
    cmpq %rax, %rdx
    jge .Lafter_B_avx2

.LB_loop_avx2:
    # Check if we can use vectorized loop (need 4 elements)
    movq %r9, %rbx
    subq %rdx, %rbx         # n - i
    cmpq $4, %rbx
    jl .LB_scalar_avx2

    # Vectorized: process 4 doubles
    vmovupd (%r10,%rdx,8), %ymm1          # A[i]
    vmovupd -8(%r10,%rdx,8), %ymm2        # A[i-1]
    vmovupd 8(%r10,%rdx,8), %ymm3         # A[i+1]
    vaddpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm3, %ymm2, %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rdx,8)          # B[i]
    addq $4, %rdx
    cmpq %rax, %rdx
    jl .LB_loop_avx2

.Lafter_B_avx2:
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    movq $1, %rdx           # i = 1
    cmpq %rax, %rdx
    jge .Lafter_A_avx2

.LA_loop_avx2:
    movq %r9, %rbx
    subq %rdx, %rbx         # n - i
    cmpq $4, %rbx
    jl .LA_scalar_avx2

    vmovupd (%r11,%rdx,8), %ymm1          # B[i]
    vmovupd -8(%r11,%rdx,8), %ymm2        # B[i-1]
    vmovupd 8(%r11,%rdx,8), %ymm3         # B[i+1]
    vaddpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm3, %ymm2, %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rdx,8)          # A[i]
    addq $4, %rdx
    cmpq %rax, %rdx
    jl .LA_loop_avx2

.Lafter_A_avx2:
    decq %r8
    jnz .Ltsteps_loop_avx2
    jmp .Lend_avx2

.LB_scalar_avx2:
    # Scalar fallback for B
    vmovsd -8(%r10,%rdx,8), %xmm1
    vaddsd (%r10,%rdx,8), %xmm1, %xmm1
    vaddsd 8(%r10,%rdx,8), %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r11,%rdx,8)
    incq %rdx
    cmpq %rax, %rdx
    jl .LB_loop_avx2
    jmp .Lafter_B_avx2

.LA_scalar_avx2:
    # Scalar fallback for A
    vmovsd -8(%r11,%rdx,8), %xmm1
    vaddsd (%r11,%rdx,8), %xmm1, %xmm1
    vaddsd 8(%r11,%rdx,8), %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r10,%rdx,8)
    incq %rdx
    cmpq %rax, %rdx
    jl .LA_loop_avx2
    jmp .Lafter_A_avx2

.Lend_avx2:
    vzeroupper
    jmp .Lcleanup

.no_avx2:
    # SSE2 path
    movq %rdi, %r8          # %r8 = tsteps
    movq %rsi, %r9          # %r9 = n
    movq %rdx, %r10         # %r10 = A
    movq %rcx, %r11         # %r11 = B

    vmovsd c_one_third(%rip), %xmm0
    leaq -1(%r9), %rax      # %rax = n-1
    testq %r8, %r8
    jz .Lend_sse2

.Ltsteps_loop_sse2:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movq $1, %rdx
    cmpq %rax, %rdx
    jge .Lafter_B_sse2

.LB_loop_sse2:
    vmovsd -8(%r10,%rdx,8), %xmm1
    vaddsd (%r10,%rdx,8), %xmm1, %xmm1
    vaddsd 8(%r10,%rdx,8), %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r11,%rdx,8)
    incq %rdx
    cmpq %rax, %rdx
    jl .LB_loop_sse2

.Lafter_B_sse2:
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    movq $1, %rdx
    cmpq %rax, %rdx
    jge .Lafter_A_sse2

.LA_loop_sse2:
    vmovsd -8(%r11,%rdx,8), %xmm1
    vaddsd (%r11,%rdx,8), %xmm1, %xmm1
    vaddsd 8(%r11,%rdx,8), %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r10,%rdx,8)
    incq %rdx
    cmpq %rax, %rdx
    jl .LA_loop_sse2

.Lafter_A_sse2:
    decq %r8
    jnz .Ltsteps_loop_sse2

.Lend_sse2:
    vzeroupper

.Lcleanup:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size jacobi1d, .-jacobi1d
