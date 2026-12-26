.globl spmv
spmv:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp                  # align stack

    # Load arguments into usable registers
    movq %rdi, %rax               # rax = nrows
    movq %rsi, %r10               # r10 = ncols (not used directly)
    movq %rdx, %rbx               # rbx = rowptr
    movq %rcx, %r12               # r12 = col
    movq %r8,  %r13               # r13 = val
    movq %r9,  %r14               # r14 = x
    movq 16(%rsp), %r15           # r15 = y  (after saving 6 regs + alignment = offset 8+8 = 16 from entry stack)

    # Outer loop
    xorl %ebp, %ebp               # i = 0 (row index)

.Lrow_loop:
    cmpq %rbp, %rax
    jge .Lprocess_row             # if i < nrows continue
    jmp .Ldone

.Lprocess_row:
    # Compute row_start and row_end
    movq (%rbx,%rbp,8), %r9       # row_start = rowptr[i]
    movq 8(%rbx,%rbp,8), %rcx     # row_end   = rowptr[i+1]

    # Check if empty
    cmpq %r9, %rcx
    jne .Lrow_not_empty

    # Empty row: set y[i]=0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r15,%rbp,8)
    incq %rbp
    cmpq %rax, %rbp
    jl .Lrow_loop
    jmp .Ldone

.Lrow_not_empty:
    # Initialize accumulator
    vxorpd %ymm0, %ymm0, %ymm0    # ymm0 = 0.0 (vector accumulator)

    # k = row_start
    movq %r9, %rsi                # rsi = k

    # Compute number of elements (n = row_end - row_start)
    movq %rcx, %rdx
    subq %r9, %rdx                # rdx = n

    # Process 4-wide chunks
    cmpq $4, %rdx
    jl .Lremainder

.Lvector_loop:
    # Load 4 col indices and 4 vals, plus x values
    movq (%r12,%rsi,8), %rdi      # c0
    movq 8(%r12,%rsi,8), %r8      # c1
    movq 16(%r12,%rsi,8), %r9     # c2
    movq 24(%r12,%rsi,8), %r10    # c3

    movq (%r13,%rsi,8), %xmm1     # load low 8 bytes
    movq 8(%r13,%rsi,8), %xmm2
    movq 16(%r13,%rsi,8), %xmm3
    movq 24(%r13,%rsi,8), %xmm4

    # Build ymm1 from vals (4 doubles)
    vpunpcklqdq %xmm2, %xmm1, %xmm1
    vpunpcklqdq %xmm4, %xmm3, %xmm3
    vinsertf128 $1, %xmm3, %ymm1, %ymm1

    # Load x[c0..c3]
    movsd (%r14,%rdi,8), %xmm5
    movsd (%r14,%r8,8), %xmm6
    movsd (%r14,%r9,8), %xmm7
    movsd (%r14,%r10,8), %xmm8

    # Build ymm2 = [x[c0], x[c1], x[c2], x[c3]]
    vpunpcklqdq %xmm6, %xmm5, %xmm5
    vpunpcklqdq %xmm8, %xmm7, %xmm7
    vinsertf128 $1, %xmm7, %ymm5, %ymm2

    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $4, %rsi
    subq $4, %rdx
    cmpq $4, %rdx
    jge .Lvector_loop

.Lremainder:
    # Scalar remainder while rdx > 0
    cmpq $0, %rdx
    je .Lsum_vector

.Lscalar_loop:
    movq (%r12,%rsi,8), %rdi      # c = col[k]
    movsd (%r13,%rsi,8), %xmm1    # val
    movsd (%r14,%rdi,8), %xmm2    # x[c]
    mulsd %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0    # add to low part (we will sum later)
    incq %rsi
    decq %rdx
    jnz .Lscalar_loop

.Lsum_vector:
    # Reduce ymm0 to a single double and add scalar remainder
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    # Now xmm0 contains the total sum

    movsd %xmm0, (%r15,%rbp,8)    # y[i] = sum

    incq %rbp
    cmpq %rax, %rbp
    jl .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
