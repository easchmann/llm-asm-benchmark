.globl nrm2
.type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    movq %rdi, %rcx          # n
    xorl %eax, %eax          # i = 0
    vxorpd %ymm0, %ymm0, %ymm0   # sum4 = 0
    vxorpd %xmm1, %xmm1, %xmm1   # sum2 = 0

    # Process 4 doubles at a time
    movq %rcx, %r8
    subq $4, %r8             # n-4
    cmpq %rax, %r8
    jl .Lskip4
.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd %ymm2, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $4, %rax
    cmpq %rax, %r8
    jge .Lloop4
.Lskip4:

    # Process 2 doubles at a time
    movq %rcx, %r8
    subq $2, %r8
    cmpq %rax, %r8
    jl .Lskip2
.Lloop2:
    vmovupd (%rsi,%rax,8), %xmm2
    vmulpd %xmm2, %xmm2, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    addq $2, %rax
    cmpq %rax, %r8
    jge .Lloop2
.Lskip2:

    # Handle the last element if any
    cmpq %rcx, %rax
    jge .Ldone
    vmovsd (%rsi,%rax,8), %xmm2
    vmulsd %xmm2, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
.Ldone:

    # Reduce ymm0 (four lanes) to two lanes
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm0, %xmm2, %xmm0

    # Add the two-lane sum from leftovers
    vaddpd %xmm1, %xmm0, %xmm0

    # Reduce to scalar
    vhaddpd %xmm0, %xmm0, %xmm0

    # Square root
    vsqrtsd %xmm0, %xmm0, %xmm0

    ret
.size nrm2, .-nrm2
