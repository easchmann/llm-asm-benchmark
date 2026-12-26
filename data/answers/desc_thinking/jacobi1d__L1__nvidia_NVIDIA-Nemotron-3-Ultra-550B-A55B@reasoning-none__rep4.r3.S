.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq %rdi, %r14         # tsteps
    movq %rsi, %r12         # n
    movq %rdx, %r13         # A
    movq %rcx, %r15         # B

    # Broadcast 1/3 as double
    vmovsd .LC0(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Scalar loop over time steps
1:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3  for i=1..n-2
    movq $1, %rbp           # i = 1
    leaq -1(%r12), %r11     # end = n-1 (exclusive upper bound)

    cmpq %r11, %rbp
    jge 3f                  # skip if n <= 2 (though n>=3 per spec)

2:
    vmovsd -8(%r13,%rbp,8), %xmm1   # A[i-1]
    vaddsd (%r13,%rbp,8), %xmm1, %xmm1  # + A[i]
    vaddsd 8(%r13,%rbp,8), %xmm1, %xmm1 # + A[i+1]
    vmulsd %xmm0, %xmm1, %xmm1        # * 1/3
    vmovsd %xmm1, (%r15,%rbp,8)       # B[i]
    addq $1, %rbp
    cmpq %r11, %rbp
    jl 2b

    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3  for i=1..n-2
    movq $1, %rbp
3:
    cmpq %r11, %rbp
    jge 4f

    vmovsd -8(%r15,%rbp,8), %xmm1   # B[i-1]
    vaddsd (%r15,%rbp,8), %xmm1, %xmm1  # + B[i]
    vaddsd 8(%r15,%rbp,8), %xmm1, %xmm1 # + B[i+1]
    vmulsd %xmm0, %xmm1, %xmm1        # * 1/3
    vmovsd %xmm1, (%r13,%rbp,8)       # A[i]
    addq $1, %rbp
    cmpq %r11, %rbp
    jl 3b

4:
    decq %r14
    jnz 1b

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.LC0:
    .long 0x55555555
    .long 0x3fd55555  # 1.0/3.0 as double

.section .text
.size jacobi1d, . - jacobi1d
