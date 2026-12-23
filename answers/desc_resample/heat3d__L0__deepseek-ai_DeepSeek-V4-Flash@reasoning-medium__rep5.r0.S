.globl heat3d

.section .rodata
.align 8
.Lconst_0_125:
    .double 0.125
.Lconst_0_25:
    .double 0.25

.text
heat3d:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to stable registers
    movq %rdi, %rbx   # tsteps
    movq %rsi, %r12   # n
    movq %rdx, %r13   # A
    movq %rcx, %r14   # B

    # Load constants into XMM registers
    movsd .Lconst_0_125(%rip), %xmm8
    movsd .Lconst_0_25(%rip),  %xmm9

    # r15 = n - 2
    movq %r12, %rax
    subq $2, %rax
    movq %rax, %r15

    # rbp = n * n
    movq %r12, %rax
    imulq %r12, %rax
    movq %rax, %rbp

    # Loop over time steps
    xorq %rsi, %rsi           # t = 0
.Lt_loop:
    cmpq %rbx, %rsi
    jae .Lt_loop_end

    # -------------------------
    # Update B from A
    # -------------------------
    movq $1, %rcx             # i = 1
.LB_i_loop:
    cmpq %r15, %rcx
    jg   .LB_i_loop_end

    # r9 = i * n
    movq %rcx, %rax
    imulq %r12, %rax
    movq %rax, %r9

    movq $1, %rdx             # j = 1
.LB_j_loop:
    cmpq %r15, %rdx
    jg   .LB_j_loop_end

    # r10 = (i*n + j)*n = base
    movq %rdx, %rax
    addq %r9, %rax
    imulq %r12, %rax
    movq %rax, %r10

    movq $1, %r8              # k = 1
.LB_k_loop:
    cmpq %r15, %r8
    jg   .LB_k_loop_end

    # r11 = base + k
    movq %r10, %r11
    addq %r8, %r11

    # Load center A[base+k]
    leaq (%r13,%r11,8), %rax
    movsd (%rax), %xmm0       # center

    # Load neighbors from A
    # A[i+1][j][k] = A[base + n*n + k]
    movq %r10, %rax
    addq %rbp, %rax
    addq %r8, %rax
    movsd (%r13,%rax,8), %xmm1

    # A[i-1][j][k] = A[base - n*n + k]
    movq %r10, %rax
    subq %rbp, %rax
    addq %r8, %rax
    movsd (%r13,%rax,8), %xmm2

    # A[i][j+1][k] = A[base + n + k]
    movq %r10, %rax
    addq %r12, %rax
    addq %r8, %rax
    movsd (%r13,%rax,8), %xmm3

    # A[i][j-1][k] = A[base - n + k]
    movq %r10, %rax
    subq %r12, %rax
    addq %r8, %rax
    movsd (%r13,%rax,8), %xmm4

    # A[i][j][k+1] = A[base + k + 1]
    movq %r10, %rax
    addq %r8, %rax
    incq %rax
    movsd (%r13,%rax,8), %xmm5

    # A[i][j][k-1] = A[base + k - 1]
    movq %r10, %rax
    addq %r8, %rax
    decq %rax
    movsd (%r13,%rax,8), %xmm6

    # Sum the six neighbors
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1

    mulsd %xmm8, %xmm1        # 0.125 * sum
    mulsd %xmm9, %xmm0        # 0.25 * center
    addsd %xmm0, %xmm1        # result

    # Store to B[base+k]
    leaq (%r14,%r11,8), %rax
    movsd %xmm1, (%rax)

    incq %r8
    jmp  .LB_k_loop
.LB_k_loop_end:

    incq %rdx
    jmp  .LB_j_loop
.LB_j_loop_end:

    incq %rcx
    jmp  .LB_i_loop
.LB_i_loop_end:

    # -------------------------
    # Update A from B
    # -------------------------
    movq $1, %rcx             # i = 1
.LA_i_loop:
    cmpq %r15, %rcx
    jg   .LA_i_loop_end

    movq %rcx, %rax
    imulq %r12, %rax
    movq %rax, %r9

    movq $1, %rdx             # j = 1
.LA_j_loop:
    cmpq %r15, %rdx
    jg   .LA_j_loop_end

    movq %rdx, %rax
    addq %r9, %rax
    imulq %r12, %rax
    movq %rax, %r10

    movq $1, %r8              # k = 1
.LA_k_loop:
    cmpq %r15, %r8
    jg   .LA_k_loop_end

    movq %r10, %r11
    addq %r8, %r11

    # Load center B[base+k]
    leaq (%r14,%r11,8), %rax
    movsd (%rax), %xmm0

    # Load neighbors from B (same offsets as above)
    movq %r10, %rax
    addq %rbp, %rax
    addq %r8, %rax
    movsd (%r14,%rax,8), %xmm1

    movq %r10, %rax
    subq %rbp, %rax
    addq %r8, %rax
    movsd (%r14,%rax,8), %xmm2

    movq %r10, %rax
    addq %r12, %rax
    addq %r8, %rax
    movsd (%r14,%rax,8), %xmm3

    movq %r10, %rax
    subq %r12, %rax
    addq %r8, %rax
    movsd (%r14,%rax,8), %xmm4

    movq %r10, %rax
    addq %r8, %rax
    incq %rax
    movsd (%r14,%rax,8), %xmm5

    movq %r10, %rax
    addq %r8, %rax
    decq %rax
    movsd (%r14,%rax,8), %xmm6

    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1

    mulsd %xmm8, %xmm1
    mulsd %xmm9, %xmm0
    addsd %xmm0, %xmm1

    # Store to A[base+k]
    leaq (%r13,%r11,8), %rax
    movsd %xmm1, (%rax)

    incq %r8
    jmp  .LA_k_loop
.LA_k_loop_end:

    incq %rdx
    jmp  .LA_j_loop
.LA_j_loop_end:

    incq %rcx
    jmp  .LA_i_loop
.LA_i_loop_end:

    # Increment timer
    incq %rsi
    jmp  .Lt_loop
.Lt_loop_end:

    # Restore registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
