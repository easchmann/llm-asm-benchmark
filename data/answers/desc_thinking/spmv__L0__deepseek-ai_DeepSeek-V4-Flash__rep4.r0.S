.globl spmv
.type spmv, @function
.text

spmv:
    # Register usage:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # stack: y at 8(%rsp)

    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %r12          # r12 = nrows
    movq %rdx, %r13          # r13 = rowptr
    movq %rcx, %r14          # r14 = col
    movq %r8, %r15           # r15 = val
    movq 16(%rbp), %r10      # r10 = y

    xorl %ebx, %ebx          # rbx = row index i = 0

.row_loop:
    cmpq %r12, %rbx
    jge .done

    movq (%r13,%rbx,8), %r11 # r11 = rowptr[i]
    movq 8(%r13,%rbx,8), %rax # rax = rowptr[i+1]
    
    # Initialize sum to 0
    vxorpd %ymm0, %ymm0, %ymm0  # accumulate partial sums (8 doubles)
    vxorpd %ymm1, %ymm1, %ymm1  # second accumulator for unrolling
    
    # Check if row is empty
    cmpq %rax, %r11
    je .empty_row

    movq %r11, %rcx           # rcx = k = rowptr[i]
    movq %rax, %rdx           # rdx = end = rowptr[i+1]

    # Main loop: process 8 elements at a time
    leaq -8(%rdx), %r9        # r9 = end - 8
    cmpq %r9, %rcx
    jg .remaining             # if k > end-8, only few elements

.block8:
    # Load 8 column indices
    vmovupd (%r14,%rcx,8), %ymm2   # col offsets (as doubles for index)
    vcvtdq2pd %xmm3, %ymm4         # dummy to avoid warning
    
    # Actually we need to gather values - use scalar loads for indices
    # Process 8 elements explicitly
    vmovsd (%r15,%rcx,8), %xmm5
    movq (%r14,%rcx,8), %r8
    mulsd (%r9,%r8,8), %xmm5
    vaddsd %xmm5, %xmm0, %xmm0
    
    vmovsd 8(%r15,%rcx,8), %xmm5
    movq 8(%r14,%rcx,8), %r8
    mulsd (%r9,%r8,8), %xmm5
    vaddsd %xmm5, %xmm0, %xmm0
    
    vmovsd 16(%r15,%rcx,8), %xmm5
    movq 16(%r14,%rcx,8), %r8
    mulsd (%r9,%r8,8), %xmm5
    vaddsd %xmm5, %xmm0, %xmm0
    
    vmovsd 24(%r15,%rcx,8), %xmm5
    movq 24(%r14,%rcx,8), %r8
    mulsd (%r9,%r8,8), %xmm5
    vaddsd %xmm5, %xmm0, %xmm0
    
    vmovsd 32(%r15,%rcx,8), %xmm5
    movq 32(%r14,%rcx,8), %r8
    mulsd (%r9,%r8,8), %xmm5
    vaddsd %xmm5, %xmm1, %xmm1
    
    vmovsd 40(%r15,%rcx,8), %xmm5
    movq 40(%r14,%rcx,8), %r8
    mulsd (%r9,%r8,8), %xmm5
    vaddsd %xmm5, %xmm1, %xmm1
    
    vmovsd 48(%r15,%rcx,8), %xmm5
    movq 48(%r14,%rcx,8), %r8
    mulsd (%r9,%r8,8), %xmm5
    vaddsd %xmm5, %xmm1, %xmm1
    
    vmovsd 56(%r15,%rcx,8), %xmm5
    movq 56(%r14,%rcx,8), %r8
    mulsd (%r9,%r8,8), %xmm5
    vaddsd %xmm5, %xmm1, %xmm1
    
    addq $8, %rcx
    cmpq %r9, %rcx
    jle .block8

    # Combine accumulators
    vaddsd %xmm1, %xmm0, %xmm0

.remaining:
    # Handle remaining elements (less than 8)
    cmpq %rdx, %rcx
    jge .store_result

.rem_loop:
    vmovsd (%r15,%rcx,8), %xmm5
    movq (%r14,%rcx,8), %r8
    mulsd (%r9,%r8,8), %xmm5
    vaddsd %xmm5, %xmm0, %xmm0
    incq %rcx
    cmpq %rdx, %rcx
    jl .rem_loop

.store_result:
    vmovsd %xmm0, (%r10,%rbx,8)
    jmp .next_row

.empty_row:
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%rbx,8)

.next_row:
    incq %rbx
    jmp .row_loop

.done:
    # Restore stack and return
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size spmv, .-spmv
