.globl spmv
spmv:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments into callee-saved registers
    movq %rdi, %r11          # r11 = nrows
    movq %rdx, %r12          # r12 = rowptr
    movq %rcx, %r13          # r13 = col
    movq %r8,  %r14          # r14 = val
    movq %r9,  %r15          # r15 = x

    # Load y pointer from stack (48 = 6 pushes * 8 + 8 for return address)
    movq 56(%rsp), %rbp      # rbp = y

    # Outer loop over rows
    xorq %rbx, %rbx          # i = 0
.Louter:
    cmpq %r11, %rbx
    jge .Ldone

    # Get row bounds
    movq (%r12,%rbx,8), %r10    # r10 = rowptr[i]
    movq 8(%r12,%rbx,8), %rcx   # rcx = rowptr[i+1]
    subq %r10, %rcx             # rcx = count

    # Initialize vector sum to zero
    vxorpd %ymm0, %ymm0, %ymm0

    # Vector loop: process 4 at a time
    movq %r10, %rax             # rax = k = start
    movq %rcx, %rsi             # rsi = count
    shrq $2, %rsi               # rsi = count/4
    testq %rsi, %rsi
    jz .Lscalar

.Lvector:
    # Load 4 column indices into ymm1
    vmovdqu (%r13,%rax,8), %ymm1    # ymm1 = 4 longs (indices)

    # Set mask for gather (all ones)
    vpcmpeqd %ymm2, %ymm2, %ymm2

    # Gather x[col[k..k+3]] into ymm3 (mask in ymm2)
    vpgatherqq %ymm3, (%r15,%ymm1,8), %ymm2

    # Load 4 values from val
    vmovupd (%r14,%rax,8), %ymm4

    # Multiply and accumulate
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    addq $4, %rax
    decq %rsi
    jnz .Lvector

.Lscalar:
    # First, reduce vector sum to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovq %xmm0, %rdx           # rdx = scalar sum from vector part

    # Handle remaining elements (0..3)
    movq %rcx, %rsi
    andq $3, %rsi               # remainder

.Ltail:
    testq %rsi, %rsi
    jz .Lstore

    # Load col[k], index into x, multiply with val[k]
    movq (%r13,%rax,8), %rdi
    vmovsd (%r15,%rdi,8), %xmm1
    vmulsd (%r14,%rax,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %rax
    decq %rsi
    jmp .Ltail

.Lstore:
    # Store to y[i]
    vmovsd %xmm0, (%rbp,%rbx,8)

    # Next row
    incq %rbx
    jmp .Louter

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
