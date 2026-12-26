    .section .rodata
    .align 8
.LC0:
    .double 0.33333333333333333333   # 1/3

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments
    movq %rdi, %rbx          # tsteps
    movq %rsi, %r12          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # B

    # inner = n - 2
    leaq -2(%r12), %r13      # inner

    # Broadcast 1/3 into ymm8 (also xmm8 holds it)
    vbroadcastsd .LC0(%rip), %ymm8

    # Outer loop over tsteps
    testq %rbx, %rbx
    jle .L_end

.L_outer_loop:
    # --- First pass: B[i] = (A[i-1]+A[i]+A[i+1])/3 for i=1..inner ---
    # Vector loop: process 4 elements at a time while i <= inner-3
    movq $1, %rcx            # i = 1
    movq %r13, %rax          # inner
    subq $3, %rax            # limit = inner - 3
    cmpq %rax, %rcx
    jg .L_B_tail            # if 1 > limit, skip vector loop

.L_B_vec_loop:
    # Load A[i-1], A[i], A[i+1] (4 doubles each)
    movq %rcx, %r8
    decq %r8                # i-1
    shlq $3, %r8            # (i-1)*8
    leaq (%r14,%r8), %r9    # &A[i-1]
    vmovupd (%r9), %ymm1    # A[i-1..i+2]
    leaq 8(%r9), %r9        # &A[i]
    vmovupd (%r9), %ymm2    # A[i..i+3]
    leaq 8(%r9), %r9        # &A[i+1]
    vmovupd (%r9), %ymm3    # A[i+1..i+4]

    # sum and divide by 3
    vaddpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmulpd %ymm8, %ymm4, %ymm4

    # Store to B[i..i+3]
    movq %rcx, %r8
    shlq $3, %r8            # i*8
    leaq (%r15,%r8), %r9    # &B[i]
    vmovupd %ymm4, (%r9)

    # Increment i by 4
    addq $4, %rcx
    cmpq %rax, %rcx
    jle .L_B_vec_loop

.L_B_tail:
    # Tail scalar for remaining i
    cmpq %r13, %rcx
    jg .L_B_done

.L_B_scalar:
    movq %rcx, %r8
    shlq $3, %r8            # i*8
    movq %r14, %rax
    addq %r8, %rax          # &A[i]
    movsd -8(%rax), %xmm0   # A[i-1]
    addsd (%rax), %xmm0     # A[i]
    addsd 8(%rax), %xmm0    # A[i+1]
    mulsd %xmm8, %xmm0
    movq %r15, %rax
    addq %r8, %rax          # &B[i]
    movsd %xmm0, (%rax)
    incq %rcx
    cmpq %r13, %rcx
    jle .L_B_scalar

.L_B_done:

    # --- Second pass: A[i] = (B[i-1]+B[i]+B[i+1])/3 for i=1..inner ---
    movq $1, %rcx            # i = 1
    movq %r13, %rax
    subq $3, %rax            # limit = inner - 3
    cmpq %rax, %rcx
    jg .L_A_tail

.L_A_vec_loop:
    # Load B[i-1], B[i], B[i+1]
    movq %rcx, %r8
    decq %r8
    shlq $3, %r8
    leaq (%r15,%r8), %r9    # &B[i-1]
    vmovupd (%r9), %ymm1
    leaq 8(%r9), %r9        # &B[i]
    vmovupd (%r9), %ymm2
    leaq 8(%r9), %r9        # &B[i+1]
    vmovupd (%r9), %ymm3

    vaddpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmulpd %ymm8, %ymm4, %ymm4

    # Store to A[i..i+3]
    movq %rcx, %r8
    shlq $3, %r8
    leaq (%r14,%r8), %r9    # &A[i]
    vmovupd %ymm4, (%r9)

    addq $4, %rcx
    cmpq %rax, %rcx
    jle .L_A_vec_loop

.L_A_tail:
    cmpq %r13, %rcx
    jg .L_A_done

.L_A_scalar:
    movq %rcx, %r8
    shlq $3, %r8
    movq %r15, %rax
    addq %r8, %rax          # &B[i]
    movsd -8(%rax), %xmm0
    addsd (%rax), %xmm0
    addsd 8(%rax), %xmm0
    mulsd %xmm8, %xmm0
    movq %r14, %rax
    addq %r8, %rax          # &A[i]
    movsd %xmm0, (%rax)
    incq %rcx
    cmpq %r13, %rcx
    jle .L_A_scalar

.L_A_done:

    decq %rbx
    jnz .L_outer_loop

.L_end:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
