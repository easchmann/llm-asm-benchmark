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

    # Load y pointer from stack 
    # After 6 pushes, stack has: return addr, y
    # So y is at 48(%rsp) where 48 = 6*8 + 0
    movq 48(%rsp), %rbp      # rbp = y

    # Outer loop over rows
    xorq %rbx, %rbx          # i = 0
.Louter:
    cmpq %r11, %rbx
    jge .Ldone

    # Get row bounds
    movq (%r12,%rbx,8), %r10    # r10 = rowptr[i]
    movq 8(%r12,%rbx,8), %rcx   # rcx = rowptr[i+1]
    subq %r10, %rcx             # rcx = count

    # Initialize scalar sum and vector sum
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %xmm5, %xmm5, %xmm5  # scalar sum = 0

    # Vector loop: process 4 at a time
    movq %r10, %rax             # rax = k = start
    movq %rcx, %rsi             # rsi = count
    movq %rsi, %rdx             # rdx = count (save for scalar tail)
    shrq $2, %rsi               # rsi = count/4
    testq %rsi, %rsi
    jz .Lscalar

.Lvector:
    # Load 4 column indices into ymm1
    vmovdqu (%r13,%rax,8), %ymm1    # ymm1 = 4 longs (indices)

    # Set mask for gather (all ones)
    vpcmpeqd %ymm2, %ymm2, %ymm2

    # Gather x[col[k..k+3]] into ymm3 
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
    # First, reduce vector sum to scalar and add to xmm5
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm0, %xmm5, %xmm5    # add vector part to scalar accumulator

    # Handle remaining elements (0..3)
    movq %rdx, %rsi
    andq $3, %rsi               # remainder

.Ltail:
    testq %rsi, %rsi
    jz .Lstore

    # Load col[k], index into x, multiply with val[k]
    movq (%r13,%rax,8), %rdi    # rdi = col[k]
    vmovsd (%r15,%rdi,8), %xmm1 # x[col[k]]
    vmulsd (%r14,%rax,8), %xmm1, %xmm1  # val[k] * x[col[k]]
    vaddsd %xmm1, %xmm5, %xmm5

    incq %rax
    decq %rsi
    jmp .Ltail

.Lstore:
    # Store to y[i]
    vmovsd %xmm5, (%rbp,%rbx,8)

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
