    .text
    .globl heat3d
heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r12    # tsteps
    movq %rsi, %r13    # n
    movq %rdx, %r14    # A
    movq %rcx, %r15    # B

    # Compute n-2 -> r9
    leaq -2(%r13), %r9

    # Compute n*8 -> r10
    movq %r13, %rax
    shlq $3, %rax
    movq %rax, %r10

    # Compute n*n -> r11
    movq %r13, %rax
    imulq %r13, %rax
    movq %rax, %r11

    # Load constants
    movsd .Lconst125(%rip), %xmm8
    movsd .Lconst025(%rip), %xmm9

    # Loop over tsteps
.Ltstep_loop:
    testq %r12, %r12
    jz .Ldone

    # Forward pass: compute B from A
    movq $1, %rbx       # i = 1
.L_fwd_i_loop:
    cmpq %r9, %rbx
    jg .L_fwd_i_done
    movq $1, %rbp       # j = 1
.L_fwd_j_loop:
    cmpq %r9, %rbp
    jg .L_fwd_j_done
    movq $1, %rcx       # k = 1
.L_fwd_k_loop:
    cmpq %r9, %rcx
    jg .L_fwd_k_done

    # Compute index = (i*n + j)*n + k
    movq %rbx, %rax
    imulq %r13, %rax
    addq %rbp, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    # rax = index

    # rsi = index * 8 (byte offset)
    movq %rax, %rsi
    shlq $3, %rsi

    # Load A[index]
    movsd (%r14,%rsi), %xmm0
    # Load A[index+1]
    movsd 8(%r14,%rsi), %xmm1
    # Load A[index-1]
    movsd -8(%r14,%rsi), %xmm2
    # Load A[index+n]
    movq %rsi, %rdi
    addq %r10, %rdi
    movsd (%r14,%rdi), %xmm3
    # Load A[index-n]
    movq %rsi, %rdi
    subq %r10, %rdi
    movsd (%r14,%rdi), %xmm4
    # Load A[index+n*n]
    movq %r11, %rdi
    shlq $3, %rdi
    addq %rsi, %rdi
    movsd (%r14,%rdi), %xmm5
    # Load A[index-n*n]
    movq %r11, %rdi
    shlq $3, %rdi
    movq %rsi, %rax
    subq %rdi, %rax
    movsd (%r14,%rax), %xmm6

    # Compute sum = A[k+1]+A[k-1]+A[j+1]+A[j-1]+A[i+1]+A[i-1]
    vaddsd %xmm1, %xmm2, %xmm7
    vaddsd %xmm3, %xmm7, %xmm7
    vaddsd %xmm4, %xmm7, %xmm7
    vaddsd %xmm5, %xmm7, %xmm7
    vaddsd %xmm6, %xmm7, %xmm7

    # xmm7 = 0.125 * sum
    vmulsd %xmm8, %xmm7, %xmm7

    # xmm0 = 0.25 * A
    vmulsd %xmm9, %xmm0, %xmm0

    # xmm0 = result
    vaddsd %xmm7, %xmm0, %xmm0

    # Store to B[index]
    movsd %xmm0, (%r15,%rsi)

    incq %rcx
    jmp .L_fwd_k_loop
.L_fwd_k_done:
    incq %rbp
    jmp .L_fwd_j_loop
.L_fwd_j_done:
    incq %rbx
    jmp .L_fwd_i_loop
.L_fwd_i_done:

    # Backward pass: compute A from B
    movq $1, %rbx
.L_bwd_i_loop:
    cmpq %r9, %rbx
    jg .L_bwd_i_done
    movq $1, %rbp
.L_bwd_j_loop:
    cmpq %r9, %rbp
    jg .L_bwd_j_done
    movq $1, %rcx
.L_bwd_k_loop:
    cmpq %r9, %rcx
    jg .L_bwd_k_done

    # Compute index
    movq %rbx, %rax
    imulq %r13, %rax
    addq %rbp, %rax
    imulq %r13, %rax
    addq %rcx, %rax

    movq %rax, %rsi
    shlq $3, %rsi

    # Load B[index] and neighbors (source is B = r15)
    movsd (%r15,%rsi), %xmm0
    movsd 8(%r15,%rsi), %xmm1
    movsd -8(%r15,%rsi), %xmm2
    movq %rsi, %rdi
    addq %r10, %rdi
    movsd (%r15,%rdi), %xmm3
    movq %rsi, %rdi
    subq %r10, %rdi
    movsd (%r15,%rdi), %xmm4
    movq %r11, %rdi
    shlq $3, %rdi
    addq %rsi, %rdi
    movsd (%r15,%rdi), %xmm5
    movq %r11, %rdi
    shlq $3, %rdi
    movq %rsi, %rax
    subq %rdi, %rax
    movsd (%r15,%rax), %xmm6

    # Compute sum
    vaddsd %xmm1, %xmm2, %xmm7
    vaddsd %xmm3, %xmm7, %xmm7
    vaddsd %xmm4, %xmm7, %xmm7
    vaddsd %xmm5, %xmm7, %xmm7
    vaddsd %xmm6, %xmm7, %xmm7

    # xmm7 = 0.125 * sum
    vmulsd %xmm8, %xmm7, %xmm7

    # xmm0 = 0.25 * B
    vmulsd %xmm9, %xmm0, %xmm0

    # xmm0 = result
    vaddsd %xmm7, %xmm0, %xmm0

    # Store to A[index]
    movsd %xmm0, (%r14,%rsi)

    incq %rcx
    jmp .L_bwd_k_loop
.L_bwd_k_done:
    incq %rbp
    jmp .L_bwd_j_loop
.L_bwd_j_done:
    incq %rbx
    jmp .L_bwd_i_loop
.L_bwd_i_done:

    # Decrement tsteps and loop
    decq %r12
    jmp .Ltstep_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
    .align 8
.Lconst125: .double 0.125
.Lconst025: .double 0.25
