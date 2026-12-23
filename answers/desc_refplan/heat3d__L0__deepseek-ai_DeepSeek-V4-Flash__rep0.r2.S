    .text
    .globl heat3d
    .type heat3d, @function

    .section .rodata
    .align 32
.Lhalf:
    .double 0.125

    .text
heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = 2 * tsteps (half-step count)
    lea (%rdi, %rdi), %rdi

    # Save n and constants
    mov %rsi, %r15           # n
    mov %rsi, %r11           # n
    imul %r11, %r11          # n*n
    shlq $3, %r11            # 8*n*n bytes per i-plane

    # Precompute vector loop limit: r12 = 1 + ((n-2) & -4)
    lea -2(%rsi), %rax
    andq $-4, %rax
    addq $1, %rax
    mov %rax, %r12

    # tsteps already doubled in rdi

.half_loop:
    # rdx = source, rcx = dest
    # Setup i-loop: i from 1 to n-2
    mov $1, %r8

.i_loop:
    # Base offset for plane i: (i * n) * n * 8
    mov %r8, %rax
    imul %r15, %rax
    imul %r15, %rax
    shlq $3, %rax

    # Source center line = rdx + rax, dest = rcx + rax
    mov %rdx, %rbx
    add %rax, %rbx           # current source center
    mov %rcx, %r14
    add %rax, %r14           # current dest center

    # Neighbor pointers: rbp = i-1, r13 = i+1
    mov %rbx, %rbp
    sub %r11, %rbp
    mov %rbx, %r13
    add %r11, %r13

    # j-loop: j from 1 to n-2
    mov $1, %r9

.j_loop:
    # offset for j: (j * n) * 8
    mov %r9, %rax
    imul %r15, %rax
    shlq $3, %rax

    # Pointers for this (i,j):
    # center source = rbx + rax
    # center dest = r14 + rax
    # j-1 = center - 8*n, j+1 = center + 8*n
    mov %rbx, %r10
    add %rax, %r10           # center
    mov %r14, %rdi
    add %rax, %rdi           # dest center

    # j-1 and j+1 relative to center
    mov %r15, %rsi           # n (used for delta)
    imul $8, %rsi, %rsi      # 8*n bytes

    mov %r10, %r12
    sub %rsi, %r12           # j-1 pointer
    mov %r10, %r13
    add %rsi, %r13           # j+1 pointer

    # k-vector loop
    mov $1, %r10
    cmpq %r12, %r10
    jge .scalar_start

.vector_loop:
    # Load 4 doubles at offset 8*k
    mov %r10, %rcx
    shlq $3, %rcx

    # Center values
    vmovupd (%r10,%rcx), %ymm0   # center

    # 2*center
    vaddpd %ymm0, %ymm0, %ymm1

    # d_i = (i+1) + (i-1) - 2*center
    vmovupd 8(%r13,%rcx), %ymm2  # i+1 (r13 = i+1 base)
    vsubpd %ymm1, %ymm2, %ymm2
    vmovupd 8(%rbp,%rcx), %ymm3  # i-1 (rbp = i-1 base)
    vaddpd %ymm3, %ymm2, %ymm2

    # d_j = (j+1) + (j-1) - 2*center
    vmovupd 8(%r13,%rcx), %ymm4  # j+1 (r13 currently j+1)
    vmovupd 8(%r12,%rcx), %ymm5  # j-1 (r12 = j-1)
    vaddpd %ymm5, %ymm4, %ymm4
    vsubpd %ymm1, %ymm4, %ymm4

    # d_k = (k+1) + (k-1) - 2*center
    vmovupd 16(%r10,%rcx), %ymm5  # k+1
    vmovupd (%r10,%rcx), %ymm6    # k-1 (since base+8*(k-1) = base+8*k-8)
    vaddpd %ymm6, %ymm5, %ymm5
    vsubpd %ymm1, %ymm5, %ymm5

    # Result = 0.125*(d_i + d_j + d_k) + center
    vmulpd %ymm15, %ymm2, %ymm2
    vmulpd %ymm15, %ymm4, %ymm4
    vmulpd %ymm15, %ymm5, %ymm5
    vaddpd %ymm4, %ymm2, %ymm2
    vaddpd %ymm5, %ymm2, %ymm2
    vaddpd %ymm0, %ymm2, %ymm2

    # Store to dest
    vmovupd %ymm2, (%rdi,%rcx)

    addq $4, %r10
    cmpq %r12, %r10
    jl .vector_loop

.scalar_start:
    # scalar k from r10 to n-2
.scalar_loop:
    cmpq %r15, %r10
    jge .next_j

    mov %r10, %rcx
    shlq $3, %rcx

    # scalar center
    movsd (%r10,%rcx), %xmm0
    movsd %xmm0, %xmm1
    addsd %xmm0, %xmm1       # 2*center

    # d_i
    movsd 8(%r13,%rcx), %xmm2
    subsd %xmm1, %xmm2
    movsd 8(%rbp,%rcx), %xmm3
    addsd %xmm3, %xmm2

    # d_j
    movsd 8(%r13,%rcx), %xmm4
    movsd 8(%r12,%rcx), %xmm5
    addsd %xmm5, %xmm4
    subsd %xmm1, %xmm4

    # d_k
    movsd 16(%r10,%rcx), %xmm5
    movsd (%r10,%rcx), %xmm6  # k-1 = center - 8
    addsd %xmm6, %xmm5
    subsd %xmm1, %xmm5

    # result
    mulsd .Lhalf(%rip), %xmm2
    mulsd .Lhalf(%rip), %xmm4
    mulsd .Lhalf(%rip), %xmm5
    addsd %xmm4, %xmm2
    addsd %xmm5, %xmm2
    addsd %xmm0, %xmm2

    movsd %xmm2, (%rdi,%rcx)

    incq %r10
    jmp .scalar_loop

.next_j:
    incq %r9
    cmpq %r15, %r9
    jl .j_loop

    # next i
    incq %r8
    cmpq %r15, %r8
    jl .i_loop

    # swap source/dest
    mov %rdx, %rax
    mov %rcx, %rdx
    mov %rax, %rcx

    decq %rdi
    jnz .half_loop

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size heat3d, .-heat3d
