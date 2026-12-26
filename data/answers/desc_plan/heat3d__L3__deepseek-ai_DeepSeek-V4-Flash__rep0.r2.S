    .text
    .globl heat3d
    .type heat3d, @function

    .section .rodata
    .align 8
.Lconst_0125:
    .double 0.125

    .text
heat3d:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved regs
    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # Precompute common values
    movq    %r13, %r8           # n
    subq    $2, %r8             # n-2 (loop upper bound for interior)
    movq    %r13, %r9
    imulq   %r13, %r9           # n*n
    movq    %r9, %r10
    shlq    $3, %r10            # n*n*8 (i-stride in bytes)
    movq    %r13, %rax
    shlq    $3, %rax            # n*8 (j-stride in bytes)
    movq    %rax, %rbx          # save j-stride in rbx

    # Outer loop over tsteps
    movq    $0, %rbp            # step counter = 0
.Ltstep:
    cmpq    %r12, %rbp
    jae     .Ldone

    # ----- A -> B pass -----
    # i from 1 to n-2
    movq    $1, %rsi
.Li_loop_AB:
    cmpq    %r8, %rsi
    ja      .Ldone_i_AB

    # j from 1 to n-2
    movq    $1, %rdi
.Lj_loop_AB:
    cmpq    %r8, %rdi
    ja      .Ldone_j_AB

    # k from 1 to n-2
    movq    $1, %rcx
.Lk_loop_AB:
    cmpq    %r8, %rcx
    ja      .Ldone_k_AB

    # Compute index = ((i*n + j)*n + k) * 8
    movq    %rsi, %rax
    imulq   %r9, %rax           # i*n*n
    movq    %rdi, %r11
    imulq   %r13, %r11          # j*n
    addq    %r11, %rax
    addq    %rcx, %rax
    shlq    $3, %rax            # *8

    # Keep index in r11
    movq    %rax, %r11

    # Sum of 6 neighbors from A (source = r14)
    movsd   (%r14,%r11), %xmm0  # start with center (will subtract later)
    
    # i-1
    movq    %r11, %rdx
    subq    %r10, %rdx
    movsd   (%r14,%rdx), %xmm1
    addsd   %xmm1, %xmm0
    # i+1
    movq    %r11, %rdx
    addq    %r10, %rdx
    movsd   (%r14,%rdx), %xmm1
    addsd   %xmm1, %xmm0
    # j-1
    movq    %r11, %rdx
    subq    %rbx, %rdx
    movsd   (%r14,%rdx), %xmm1
    addsd   %xmm1, %xmm0
    # j+1
    movq    %r11, %rdx
    addq    %rbx, %rdx
    movsd   (%r14,%rdx), %xmm1
    addsd   %xmm1, %xmm0
    # k-1
    movq    %r11, %rdx
    subq    $8, %rdx
    movsd   (%r14,%rdx), %xmm1
    addsd   %xmm1, %xmm0
    # k+1
    movq    %r11, %rdx
    addq    $8, %rdx
    movsd   (%r14,%rdx), %xmm1
    addsd   %xmm1, %xmm0

    # Now xmm0 = sum of 6 neighbors = center + 6 neighbors
    # Extract center separately
    movsd   (%r14,%r11), %xmm1  # center

    # Compute: result = center + 0.125 * (neighbor_sum - 6*center)
    # where neighbor_sum = xmm0 - center
    # So result = center + 0.125 * (xmm0 - center - 6*center) 
    #           = center + 0.125 * (xmm0 - 7*center)
    #           = center + 0.125*xmm0 - 0.875*center
    #           = 0.125*xmm0 + 0.125*center
    
    # Simpler: compute directly
    # xmm2 = 6*center
    movsd   %xmm1, %xmm2
    addsd   %xmm1, %xmm2        # 2*center
    addsd   %xmm1, %xmm2        # 3*center
    addsd   %xmm1, %xmm2        # 4*center
    addsd   %xmm1, %xmm2        # 5*center
    addsd   %xmm1, %xmm2        # 6*center
    
    # xmm0 = xmm0 - center (neighbor sum without center)
    subsd   %xmm1, %xmm0
    # xmm0 = xmm0 - 6*center
    subsd   %xmm2, %xmm0        # sum_neighbors_without_center - 6*center
    # xmm0 = 0.125 * xmm0
    mulsd   .Lconst_0125(%rip), %xmm0
    # xmm0 = xmm0 + center
    addsd   %xmm1, %xmm0
    
    # Store to B (dest = r15)
    movsd   %xmm0, (%r15,%r11)

    # increment k
    incq    %rcx
    jmp     .Lk_loop_AB
.Ldone_k_AB:
    incq    %rdi
    jmp     .Lj_loop_AB
.Ldone_j_AB:
    incq    %rsi
    jmp     .Li_loop_AB
.Ldone_i_AB:

    # ----- B -> A pass -----
    # Same loops but source = B (r15) and dest = A (r14)
    movq    $1, %rsi
.Li_loop_BA:
    cmpq    %r8, %rsi
    ja      .Ldone_i_BA

    movq    $1, %rdi
.Lj_loop_BA:
    cmpq    %r8, %rdi
    ja      .Ldone_j_BA

    movq    $1, %rcx
.Lk_loop_BA:
    cmpq    %r8, %rcx
    ja      .Ldone_k_BA

    # Compute index
    movq    %rsi, %rax
    imulq   %r9, %rax           # i*n*n
    movq    %rdi, %r11
    imulq   %r13, %r11          # j*n
    addq    %r11, %rax
    addq    %rcx, %rax
    shlq    $3, %rax

    movq    %rax, %r11

    # Sum of 6 neighbors from B (source = r15)
    movsd   (%r15,%r11), %xmm0  # start with center
    
    # i-1
    movq    %r11, %rdx
    subq    %r10, %rdx
    movsd   (%r15,%rdx), %xmm1
    addsd   %xmm1, %xmm0
    # i+1
    movq    %r11, %rdx
    addq    %r10, %rdx
    movsd   (%r15,%rdx), %xmm1
    addsd   %xmm1, %xmm0
    # j-1
    movq    %r11, %rdx
    subq    %rbx, %rdx
    movsd   (%r15,%rdx), %xmm1
    addsd   %xmm1, %xmm0
    # j+1
    movq    %r11, %rdx
    addq    %rbx, %rdx
    movsd   (%r15,%rdx), %xmm1
    addsd   %xmm1, %xmm0
    # k-1
    movq    %r11, %rdx
    subq    $8, %rdx
    movsd   (%r15,%rdx), %xmm1
    addsd   %xmm1, %xmm0
    # k+1
    movq    %r11, %rdx
    addq    $8, %rdx
    movsd   (%r15,%rdx), %xmm1
    addsd   %xmm1, %xmm0

    # Extract center
    movsd   (%r15,%r11), %xmm1

    # Same formula: result = center + 0.125*(sum_without_center - 6*center)
    movsd   %xmm1, %xmm2
    addsd   %xmm1, %xmm2        # 2*center
    addsd   %xmm1, %xmm2        # 3*center
    addsd   %xmm1, %xmm2        # 4*center
    addsd   %xmm1, %xmm2        # 5*center
    addsd   %xmm1, %xmm2        # 6*center
    
    subsd   %xmm1, %xmm0        # neighbor_sum_without_center
    subsd   %xmm2, %xmm0        # - 6*center
    mulsd   .Lconst_0125(%rip), %xmm0
    addsd   %xmm1, %xmm0
    
    # Store to A (dest = r14)
    movsd   %xmm0, (%r14,%r11)

    incq    %rcx
    jmp     .Lk_loop_BA
.Ldone_k_BA:
    incq    %rdi
    jmp     .Lj_loop_BA
.Ldone_j_BA:
    incq    %rsi
    jmp     .Li_loop_BA
.Ldone_i_BA:

    # increment tstep counter
    incq    %rbp
    jmp     .Ltstep

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size heat3d, .-heat3d
