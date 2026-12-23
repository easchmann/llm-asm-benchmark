.globl spmv

.text
spmv:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments
    movq %rdi, %rax          # rax = nrows
    movq %rdx, %rbx          # rbx = rowptr
    movq %rcx, %r12          # r12 = col
    movq %r8,  %r13          # r13 = val
    movq %r9,  %r14          # r14 = x
    movq 48(%rsp), %r15      # r15 = y (after 6 pushes: 48(%rsp))

    xorl %ebp, %ebp          # i = 0

.Lrow_loop:
    cmpq %rax, %rbp
    jge .Ldone               # if i >= nrows, done

    # row_start = rowptr[i], row_end = rowptr[i+1]
    movq (%rbx,%rbp,8), %r9   # row_start
    movq 8(%rbx,%rbp,8), %rcx # row_end

    cmpq %r9, %rcx
    jne .Lrow_not_empty

    # Empty row: y[i] = 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r15,%rbp,8)
    incq %rbp
    jmp .Lrow_loop

.Lrow_not_empty:
    # Initialize vector accumulator
    vxorpd %ymm0, %ymm0, %ymm0
    # Scalar accumulator for remainder
    vxorpd %xmm5, %xmm5, %xmm5

    # k = row_start; rdx = row_end - row_start
    movq %r9, %rsi
    movq %rcx, %rdx
    subq %r9, %rdx           # rdx = number of elements

    cmpq $4, %rdx
    jl .Lremainder

.Lvector_loop:
    # Load 4 column indices (as 64-bit integers)
    movq (%r12,%rsi,8), %rdi   # c0
    movq 8(%r12,%rsi,8), %r8   # c1
    movq 16(%r12,%rsi,8), %r9  # c2
    movq 24(%r12,%rsi,8), %r10 # c3

    # Load 4 values from val[k..k+3] into xmm1-xmm4 (as doubles)
    movsd (%r13,%rsi,8), %xmm1
    movsd 8(%r13,%rsi,8), %xmm2
    movsd 16(%r13,%rsi,8), %xmm3
    movsd 24(%r13,%rsi,8), %xmm4

    # Build ymm1 = [val[k], val[k+1], val[k+2], val[k+3]]
    # Combine xmm1 and xmm2 -> xmm1 = [val[k], val[k+1]]
    vunpcklpd %xmm2, %xmm1, %xmm1
    # Combine xmm3 and xmm4 -> xmm3 = [val[k+2], val[k+3]]
    vunpcklpd %xmm4, %xmm3, %xmm3
    # Insert upper 128-bit lane
    vinsertf128 $1, %xmm3, %ymm1, %ymm1

    # Load x[c0], x[c1], x[c2], x[c3]
    movsd (%r14,%rdi,8), %xmm6
    movsd (%r14,%r8,8), %xmm7
    movsd (%r14,%r9,8), %xmm8
    movsd (%r14,%r10,8), %xmm9

    # Build ymm2 = [x[c0], x[c1], x[c2], x[c3]]
    vunpcklpd %xmm7, %xmm6, %xmm6
    vunpcklpd %xmm9, %xmm8, %xmm8
    vinsertf128 $1, %xmm8, %ymm6, %ymm2

    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $4, %rsi
    subq $4, %rdx
    cmpq $4, %rdx
    jge .Lvector_loop

.Lremainder:
    cmpq $0, %rdx
    je .Lsum_vector

.Lscalar_loop:
    movq (%r12,%rsi,8), %rdi   # c = col[k]
    movsd (%r13,%rsi,8), %xmm1 # val
    movsd (%r14,%rdi,8), %xmm2 # x[c]
    mulsd %xmm2, %xmm1
    vaddsd %xmm1, %xmm5, %xmm5 # scalar accumulator
    incq %rsi
    decq %rdx
    jnz .Lscalar_loop

.Lsum_vector:
    # Reduce ymm0 to single double in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # Add scalar remainder
    vaddsd %xmm5, %xmm0, %xmm0

    # Store result
    movsd %xmm0, (%r15,%rbp,8)

    incq %rbp
    jmp .Lrow_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
