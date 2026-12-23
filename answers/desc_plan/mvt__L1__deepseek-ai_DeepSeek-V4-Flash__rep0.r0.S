    .text
    .globl mvt
    .type mvt, @function

mvt:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Save arguments to callee-saved registers
    movq    %rdi, %rbx          # rbx = n
    movq    %rsi, %r12          # r12 = x1
    movq    %rdx, %r13          # r13 = x2
    movq    %rcx, %r14          # r14 = y_1 (will be used for row access)
    movq    %r8,  %r15          # r15 = y_2 (will be used for column access)
    movq    %r9,  %rcx          # rcx = A (will use rcx as base for A)
    
    # Save original pointers for quick restore
    pushq   %r12                # save x1 pointer
    pushq   %r13                # save x2 pointer
    pushq   %rcx                # save A pointer
    
    # Initialize row pointer for x1 loop
    movq    (%rsp), %r12        # r12 = x1
    movq    8(%rsp), %r13       # r13 = x2
    movq    16(%rsp), %rcx      # rcx = A
    
    # Part A: Row-wise x1 update
    xorq    %rax, %rax          # row counter = 0
.row_loop:
    cmpq    %rbx, %rax          # compare row counter with n
    jge     .row_loop_done
    
    # Save loop state
    movq    %rax, %rdi          # save row counter
    imulq   %rbx, %rax          # rax = row * n
    leaq    (%rcx, %rax, 8), %r14  # r14 = A[row*n]
    
    # Load initial x1[row]
    movsd   (%r12), %xmm0       # xmm0 = x1[row]
    
    # Initialize vector accumulator
    vxorpd  %ymm1, %ymm1, %ymm1 # ymm1 = 0
    vxorpd  %ymm2, %ymm2, %ymm2 # ymm2 = 0 (unroll accumulator)
    
    # Determine vector length
    movq    %rbx, %r9           # r9 = n
    andq    $~3, %r9            # r9 = n - (n % 4)
    jz      .row_scalar_only    # if n < 4, skip vector loop
    
    # Vector inner loop (process 4 elements at a time)
    xorq    %r8, %r8            # vector index = 0
.row_vector_loop:
    cmpq    %r9, %r8            # compare index with vector count
    jge     .row_vector_done
    
    # Load 4 A values
    vmovupd (%r14, %r8, 8), %ymm3
    # Load 4 y_1 values
    vmovupd (%r15, %r8, 8), %ymm4
    
    # FMA: ymm1 += A * y_1
    vfmadd231pd %ymm4, %ymm3, %ymm1
    
    addq    $4, %r8             # advance index
    jmp     .row_vector_loop
    
.row_vector_done:
    # Horizontal sum of vector accumulator
    vextractf128 $1, %ymm1, %xmm2   # xmm2 = high 2 doubles
    vaddpd  %xmm2, %xmm1, %xmm1     # xmm1 = low + high (2 doubles)
    vhaddpd %xmm1, %xmm1, %xmm1     # xmm1 = sum of the 2 doubles
    vmovsd  %xmm1, %xmm0            # add to scalar accumulator (xmm0)
    
    # Handle remainder (n % 4)
.row_scalar_only:
    movq    %rbx, %rax
    andq    $3, %rax            # remainder = n % 4
    jz      .row_finish
    
    # Process remainder elements
    movq    %r9, %r8            # start at vector count
    leaq    (%r14, %r9, 8), %r14 # advance row pointer past vector part
    
.row_rem_loop:
    cmpq    %rbx, %r8
    jge     .row_finish
    
    movsd   (%r14), %xmm3       # load A element
    movsd   (%r15, %r8, 8), %xmm4  # load y_1 element
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm0        # accumulate
    
    addq    $8, %r14
    incq    %r8
    jmp     .row_rem_loop
    
.row_finish:
    # Store result to x1[row]
    movsd   %xmm0, (%r12)
    
    # Advance to next row
    movq    %rdi, %rax          # restore row counter
    incq    %rax                # increment
    addq    $8, %r12            # advance x1 pointer
    movq    %rax, %rbx          # store row counter (temporarily keep in rbx)
    jmp     .row_loop
    
.row_loop_done:
    # Part B: Column-wise x2 update
    movq    (%rsp), %r12        # restore x1 pointer (not needed now)
    movq    8(%rsp), %r13       # restore x2 pointer
    movq    16(%rsp), %rcx      # restore A pointer
    
    xorq    %rax, %rax          # column counter = 0
.col_loop:
    cmpq    %rbx, %rax          # compare column counter with n
    jge     .col_loop_done
    
    # Save loop state
    movq    %rax, %rdi          # save column counter
    movq    %rcx, %r15          # r15 = A (column base)
    
    # Load initial x2[col]
    movsd   (%r13), %xmm0       # xmm0 = x2[col]
    
    # Initialize vector accumulator
    vxorpd  %ymm1, %ymm1, %ymm1
    
    # Determine vector length
    movq    %rbx, %r9
    andq    $~3, %r9
    jz      .col_scalar_only
    
    # Vector inner loop (process 4 rows at a time)
    xorq    %r8, %r8            # vector index = 0
.col_vector_loop:
    cmpq    %r9, %r8
    jge     .col_vector_done
    
    # Load 4 A elements from column (stride = n*8)
    movq    %rbx, %r10          # r10 = n
    imulq   %r8, %r10           # r10 = index * n
    leaq    (%r15, %r10, 8), %r11  # r11 = base + index*n*8
    
    vmovupd (%r11), %ymm3       # load A[j*n + col] for j = index..index+3
    leaq    8(%r11), %r11
    vmovsd  (%r11), %xmm4       # load A[(index+1)*n + col]
    vmovsd  %xmm4, 8(%r11), %xmm5   # not a valid instruction - we need to fix
    # Instead, we need to gather elements from strided memory
    # Use scalar loads and build the vector
    
    # For simplicity, we'll process 4 scalar elements
    vzeroall
    # Load 4 elements from strided positions
    movq    %r8, %r10           # index
    leaq    (%r15, %r10, 8), %r11 # base + index*8 (first element)
    movsd   (%r11), %xmm3
    addq    %rbx, %r11          # advance by n
    movsd   (%r11), %xmm4
    addq    %rbx, %r11
    movsd   (%r11), %xmm5
    addq    %rbx, %r11
    movsd   (%r11), %xmm6
    # Combine into ymm3
    vmovsd  %xmm3, %xmm3, %xmm3
    vmovsd  %xmm4, %xmm4, %xmm4
    vmovsd  %xmm5, %xmm5, %xmm5
    vmovsd  %xmm6, %xmm6, %xmm6
    vpinsrq $0, %xmm3, %ymm2, %ymm3
    vpinsrq $1, %xmm4, %ymm3, %ymm3
    vpinsrq $2, %xmm5, %ymm3, %ymm3
    vpinsrq $3, %xmm6, %ymm3, %ymm3
    
    # Load y_2 elements (contiguous)
    vmovupd (%r15, %r8, 8), %ymm4
    
    # FMA
    vfmadd231pd %ymm4, %ymm3, %ymm1
    
    addq    $4, %r8
    jmp     .col_vector_loop
    
.col_vector_done:
    # Horizontal sum
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, %xmm0
    
.col_scalar_only:
    movq    %rbx, %rax
    andq    $3, %rax
    jz      .col_finish
    
    movq    %r9, %r8
    leaq    (%r15, %r9, 8), %r11 # base + vector_count*8
    
.col_rem_loop:
    cmpq    %rbx, %r8
    jge     .col_finish
    
    # Load A[rem*n + col]
    movq    %r8, %r10
    imulq   %rbx, %r10
    leaq    (%r15, %r10, 8), %r11
    movsd   (%r11), %xmm3
    movsd   (%r15, %r8, 8), %xmm4  # y_2[rem]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm0
    
    incq    %r8
    jmp     .col_rem_loop
    
.col_finish:
    # Store result to x2[col]
    movsd   %xmm0, (%r13)
    
    # Advance to next column
    movq    %rdi, %rax
    incq    %rax
    addq    $8, %r13
    movq    %rax, %rbx
    jmp     .col_loop
    
.col_loop_done:
    # Restore stack and return
    addq    $24, %rsp           # remove saved pointers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
.size mvt, .-mvt
