    .text
    .globl jacobi2d
    .p2align 4
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    # Check if tsteps <= 0 or n <= 2
    cmpq    $0, %rdi          # tsteps
    jle     .L_exit
    cmpq    $2, %rsi          # n
    jle     .L_exit

    # Set up registers
    movq    %rsi, %r12        # r12 = n
    imulq   $8, %r12          # r12 = n * 8 (row_bytes)
    movq    %rsi, %r13
    decq    %r13              # r13 = n - 1 (loop bound)
    movq    %rdi, %r14        # r14 = tsteps (outer loop counter)

    # Load constant 0.2 into xmm5
    movsd   .LC0(%rip), %xmm5

    xorl    %eax, %eax        # t = 0
.L_time_loop:
    # Phase 1: B from A
    movq    %rdx, %rbx        # rbx = A (source)
    movq    %rcx, %r15        # r15 = B (dest)

    movl    $1, %eax          # i = 1
.L_i_loop1:
    # Compute row addresses for i
    movq    %rax, %r9
    imulq   %r12, %r9         # r9 = i * row_bytes
    lea     (%rbx, %r9), %r8  # r8 = row_i (pointer to A[i])
    movq    %r8, %r10
    subq    %r12, %r10        # r10 = row_i_minus1
    movq    %r8, %r11
    addq    %r12, %r11        # r11 = row_i_plus1

    movl    $1, %ecx          # j = 1
.L_j_loop1:
    # Compute j * 8
    movq    %rcx, %r9
    imulq   $8, %r9           # r9 = j * 8

    # Compute addresses
    lea     (%r8, %r9), %rax  # rax = center
    lea     -8(%rax), %rdx    # rdx = left
    lea     8(%rax), %rsi     # rsi = right
    lea     (%r10, %r9), %rdi # rdi = up
    lea     (%r11, %r9), %r8  # r8 = down

    # Load 5 values
    movsd   (%rax), %xmm0
    movsd   (%rdx), %xmm1
    movsd   (%rsi), %xmm2
    movsd   (%rdi), %xmm3
    movsd   (%r8), %xmm4

    # Sum and multiply
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm5, %xmm0

    # Compute dest address and store
    movq    %rax, %r10
    imulq   %r12, %r10        # r10 = i * row_bytes
    addq    %r9, %r10         # r10 += j * 8
    addq    %r15, %r10        # r10 = dest address
    movsd   %xmm0, (%r10)

    # Increment j and check bound
    incq    %rcx
    cmpq    %r13, %rcx
    jle     .L_j_loop1

    # Increment i and check bound
    incq    %rax
    cmpq    %r13, %rax
    jle     .L_i_loop1

    # Phase 2: A from B
    movq    %rcx, %rbx        # rbx = B (source)
    movq    %rdx, %r15        # r15 = A (dest)

    movl    $1, %eax          # i = 1
.L_i_loop2:
    # Compute row addresses for i
    movq    %rax, %r9
    imulq   %r12, %r9         # r9 = i * row_bytes
    lea     (%rbx, %r9), %r8  # r8 = row_i (pointer to B[i])
    movq    %r8, %r10
    subq    %r12, %r10        # r10 = row_i_minus1
    movq    %r8, %r11
    addq    %r12, %r11        # r11 = row_i_plus1

    movl    $1, %ecx          # j = 1
.L_j_loop2:
    # Compute j * 8
    movq    %rcx, %r9
    imulq   $8, %r9           # r9 = j * 8

    # Compute addresses
    lea     (%r8, %r9), %rax  # rax = center
    lea     -8(%rax), %rdx    # rdx = left
    lea     8(%rax), %rsi     # rsi = right
    lea     (%r10, %r9), %rdi # rdi = up
    lea     (%r11, %r9), %r8  # r8 = down

    # Load 5 values
    movsd   (%rax), %xmm0
    movsd   (%rdx), %xmm1
    movsd   (%rsi), %xmm2
    movsd   (%rdi), %xmm3
    movsd   (%r8), %xmm4

    # Sum and multiply
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm5, %xmm0

    # Compute dest address and store
    movq    %rax, %r10
    imulq   %r12, %r10        # r10 = i * row_bytes
    addq    %r9, %r10         # r10 += j * 8
    addq    %r15, %r10        # r10 = dest address
    movsd   %xmm0, (%r10)

    # Increment j and check bound
    incq    %rcx
    cmpq    %r13, %rcx
    jle     .L_j_loop2

    # Increment i and check bound
    incq    %rax
    cmpq    %r13, %rax
    jle     .L_i_loop2

    # Next time step
    incq    %rax
    cmpq    %r14, %rax
    jle     .L_time_loop

.L_exit:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
.LC0:
    .double 0.2
