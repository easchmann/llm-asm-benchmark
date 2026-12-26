    .text
    .globl spmv
    .type spmv, @function
spmv:
    # Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $32, %rsp          # local buffer for vector accumulator

    # Load arguments into registers
    movq %rdx, %r12         # rowptr
    movq %rcx, %r13         # col
    movq %r8, %r14          # val
    movq %r9, %r15          # x
    movq 16(%rbp), %r10     # y
    movq %rdi, %r11         # nrows

    xorl %ebx, %ebx         # row index i = 0
.Lrow_loop:
    cmpq %r11, %rbx
    jge .Lloop_end

    # Load rowptr[i] and rowptr[i+1]
    movq (%r12,%rbx,8), %rax    # start index
    movq 8(%r12,%rbx,8), %rdx   # end index

    # Reset accumulators
    vxorpd %ymm0, %ymm0, %ymm0  # vector accumulator
    vxorpd %xmm5, %xmm5, %xmm5  # scalar accumulator

    # Check if row is empty
    cmpq %rdx, %rax
    jae .Lrow_store_zero

    # Check if at least 4 nonzeros remain
    movq %rdx, %rcx
    subq %rax, %rcx
    cmpq $4, %rcx
    jl .Lscalar_loop

.Lvec_loop:
    # Load 4 column indices (long) and 4 values (double)
    vmovdqu (%r13,%rax,8), %ymm1   # col indices
    vmovupd (%r14,%rax,8), %ymm2   # val

    # Gather x[col[k]] using AVX2 gather
    vpcmpeqq %ymm3, %ymm3, %ymm3   # mask = all ones
    vgatherqpd %ymm3, (%r15,%ymm1,8), %ymm4  # ymm4 = x[col]

    # Multiply and add to vector accumulator
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    addq $4, %rax

    # Check if enough elements remain for another vector iteration
    movq %rdx, %rcx
    subq %rax, %rcx
    cmpq $4, %rcx
    jge .Lvec_loop

.Lscalar_loop:
    cmpq %rdx, %rax
    jae .Lrow_done

    # Process single element
    movq (%r13,%rax,8), %rcx       # col index
    movsd (%r14,%rax,8), %xmm1     # val
    movsd (%r15,%rcx,8), %xmm2     # x[col]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm5
    incq %rax
    jmp .Lscalar_loop

.Lrow_done:
    # Reduce vector accumulator and add to scalar accumulator
    vmovupd %ymm0, (%rsp)          # store ymm0 to stack
    movsd (%rsp), %xmm1
    addsd %xmm1, %xmm5
    movsd 8(%rsp), %xmm1
    addsd %xmm1, %xmm5
    movsd 16(%rsp), %xmm1
    addsd %xmm1, %xmm5
    movsd 24(%rsp), %xmm1
    addsd %xmm1, %xmm5

    # Store result to y[i]
    movsd %xmm5, (%r10,%rbx,8)
    incq %rbx
    jmp .Lrow_loop

.Lrow_store_zero:
    # Empty row: store 0.0
    vxorpd %xmm0, %xmm0, %xmm0
    movsd %xmm0, (%r10,%rbx,8)
    incq %rbx
    jmp .Lrow_loop

.Lloop_end:
    vzeroupper
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size spmv, .-spmv
