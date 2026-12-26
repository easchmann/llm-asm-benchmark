.globl dot
.text

# double dot(long n, const double *x, const double *y)
# rdi = n, rsi = x, rdx = y
dot:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Use r8 for n (preserve original for loop)
    movq %rdi, %r8
    movq %rsi, %r9
    movq %rdx, %r10

    # Accumulator register: xmm0 = 0.0
    vxorpd %ymm0, %ymm0, %ymm0

    # Use SSE2/AVX with 4 doubles per vector
    # Check if n >= 4 for vectorization
    cmpq $4, %r8
    jl  .Lscalar_loop

    # Vectorized loop processing 4 elements at a time
    movq %r8, %rax           # copy n
    andq $-4, %rax           # number of elements in vector part
    xorq %rcx, %rcx          # i = 0

.Lvector_loop:
    vmovupd (%r9,%rcx,8), %ymm1
    vmovupd (%r10,%rcx,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    addq $4, %rcx
    cmpq %rax, %rcx
    jl .Lvector_loop

    # Reduce vector accumulator to scalar
    vextractf128 $1, %ymm0, %xmm4
    vaddpd %xmm4, %xmm0, %xmm5
    vpermilpd $0b01, %xmm5, %xmm4
    vaddsd %xmm4, %xmm5, %xmm5

    # Move accumulated result to xmm0
    vmovapd %xmm5, %xmm0

    # Handle remaining elements (n - vectorized)
    movq %r8, %rcx
    andq $3, %rcx           # remainder
    jz .Ldone

    # Scalar loop for remainder
    leaq (%r9,%rax,8), %r11
    leaq (%r10,%rax,8), %r12
    xorq %r13, %r13

.Lscalar_remainder:
    movsd (%r11,%r13,8), %xmm1
    movsd (%r12,%r13,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r13
    cmpq %rcx, %r13
    jl .Lscalar_remainder
    jmp .Ldone

.Lscalar_loop:
    # Pure scalar loop for small n (n < 4)
    xorq %rcx, %rcx
.Lscalar_loop_body:
    movsd (%r9,%rcx,8), %xmm1
    movsd (%r10,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    cmpq %r8, %rcx
    jl .Lscalar_loop_body

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
