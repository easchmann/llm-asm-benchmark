.section .rodata
.align 32
const_0_2:
    .double 0.2, 0.2, 0.2, 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    push %rbx
    push %r12
    push %r13
    push %r14
    vzeroupper

    # Load broadcast 0.2 into ymm15
    vmovupd const_0_2(%rip), %ymm15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # r14 = n - 1 (last interior row index + 1)
    mov %rsi, %r14
    dec %r14
    # r13 = row stride in bytes = 8 * n
    lea (,%rsi,8), %r13
    # half-steps = 2 * tsteps
    shl $1, %rdi

half_step_loop:
    # Initialize row pointers for interior row i = 1
    # Center row (source row 1)
    mov %rdx, %r10
    add %r13, %r10
    # Up row (source row 0)
    mov %rdx, %rbx
    # Down row (source row 2)
    mov %rdx, %r12
    add %r13, %r12
    add %r13, %r12
    # Destination row 1
    mov %rcx, %r11
    add %r13, %r11

    # Row index i = 1
    mov $1, %r8

    # Vector loop end column: rax = 1 + ((n - 2) & -4)
    mov %rsi, %rax
    sub $2, %rax
    and $-4, %rax
    add $1, %rax

row_loop:
    # Vectorized inner loop: process 4 columns at a time
    mov $1, %r9

vector_loop:
    cmp %rax, %r9
    jge scalar_loop

    # Load center, left, right from current source row
    vmovupd (%r10,%r9,8), %ymm0
    vmovupd -8(%r10,%r9,8), %ymm1
    vmovupd 8(%r10,%r9,8), %ymm2

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0

    # Load up and down from neighbour rows
    vmovupd (%rbx,%r9,8), %ymm1
    vmovupd (%r12,%r9,8), %ymm2

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0

    # Multiply by 0.2
    vmulpd %ymm15, %ymm0, %ymm0

    # Store to destination row
    vmovupd %ymm0, (%r11,%r9,8)

    add $4, %r9
    jmp vector_loop

scalar_loop:
    # Scalar cleanup for remaining columns
    cmp %r14, %r9
    jge next_row

    vmovsd (%r10,%r9,8), %xmm0
    vmovsd -8(%r10,%r9,8), %xmm1
    vmovsd 8(%r10,%r9,8), %xmm2

    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0

    vmovsd (%rbx,%r9,8), %xmm1
    vmovsd (%r12,%r9,8), %xmm2

    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0

    vmulsd %xmm15, %xmm0, %xmm0

    vmovsd %xmm0, (%r11,%r9,8)

    inc %r9
    jmp scalar_loop

next_row:
    # Advance all row pointers by one row (stride bytes)
    add %r13, %r10
    add %r13, %rbx
    add %r13, %r12
    add %r13, %r11

    inc %r8
    cmp %r14, %r8
    jl row_loop

    # Swap source and destination matrices for next half-step
    xchg %rdx, %rcx
    dec %rdi
    jnz half_step_loop

    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    vzeroupper
    ret
