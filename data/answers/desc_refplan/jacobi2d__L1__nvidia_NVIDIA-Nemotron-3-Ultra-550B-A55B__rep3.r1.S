.section .rodata
.align 32
const_0_2:
    .double 0.2, 0.2, 0.2, 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14

    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Convert tsteps to half-steps (2 * tsteps)
    shl $1, %rdi

    # Compute row_stride = 8 * n (bytes per row)
    mov %rsi, %r13
    shl $3, %r13          # r13 = 8 * n

    # Compute n_minus_2 = n - 2 (last interior row/column index)
    mov %rsi, %r14
    sub $2, %r14          # r14 = n - 2

    # Compute vector loop limit: 1 + ((n-2) & -4)
    mov %r14, %rax
    and $-4, %rax
    add $1, %rax          # rax = 1 + ((n-2) & -4)

    # Load 0.2 constant into ymm15 (broadcast)
    vmovapd const_0_2(%rip), %ymm15

half_step_loop:
    # Set up row pointers for i = 1
    # r10 = source row 1 (rdx + row_stride)
    lea (%rdx, %r13), %r10
    # rbx = source row 0 (rdx)
    mov %rdx, %rbx
    # r12 = source row 2 (rdx + 2*row_stride)
    lea (%rdx, %r13, 2), %r12
    # r11 = dest row 1 (rcx + row_stride)
    lea (%rcx, %r13), %r11

    # Row index i = 1
    mov $1, %r8

row_loop:
    # Column index j = 1
    mov $1, %r9

vector_loop:
    # Load center (row i, col j)
    vmovupd (%r10, %r9, 8), %ymm0
    # Load left (col j-1)
    vmovupd -8(%r10, %r9, 8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # Load right (col j+1)
    vmovupd 8(%r10, %r9, 8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # Load down (row i+1, col j)
    vmovupd (%r12, %r9, 8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # Load up (row i-1, col j)
    vmovupd (%rbx, %r9, 8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # Multiply by 0.2
    vmulpd %ymm15, %ymm0, %ymm0
    # Store to destination (row i, col j)
    vmovupd %ymm0, (%r11, %r9, 8)

    add $4, %r9
    cmp %rax, %r9
    jl vector_loop

scalar_loop:
    # Scalar part: j while j < n - 1 (i.e., j <= n-2)
    cmp %r14, %r9
    jg row_advance

    # Scalar computation using xmm registers, using broadcast constant from xmm15
    vmovsd (%r10, %r9, 8), %xmm0
    vmovsd -8(%r10, %r9, 8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd 8(%r10, %r9, 8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd (%r12, %r9, 8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd (%rbx, %r9, 8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r11, %r9, 8)

    inc %r9
    jmp scalar_loop

row_advance:
    # Advance all row pointers by one row
    add %r13, %r10
    add %r13, %rbx
    add %r13, %r12
    add %r13, %r11
    inc %r8
    cmp %r14, %r8
    jle row_loop

    # Swap source and destination matrices (rdx <-> rcx)
    mov %rdx, %r10
    mov %rcx, %rdx
    mov %r10, %rcx

    dec %rdi
    jnz half_step_loop

    vzeroupper
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
