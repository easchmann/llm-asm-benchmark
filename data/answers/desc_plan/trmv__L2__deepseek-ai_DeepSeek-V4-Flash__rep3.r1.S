.globl trmv
.type trmv, @function

.text

trmv:
    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Arguments:
    # %rdi = n, %rsi = L, %rdx = x, %rcx = y

    # Set up registers:
    # %r12 = n
    mov %rdi, %r12
    # %r13 = L base
    mov %rsi, %r13
    # %r14 = x base
    mov %rdx, %r14
    # %r15 = y base
    mov %rcx, %r15

    xor %r8, %r8          # i = 0

.outer_loop:
    cmp %r12, %r8
    jge .done

    # Compute row pointer: L_row = L + i*n
    mov %r8, %rax
    imul %r12, %rax       # rax = i * n
    lea (%r13, %rax, 8), %rbp   # rbp = L + i*n*8

    # Initialize vector and scalar accumulators to 0.0
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %xmm1, %xmm1, %xmm1   # scalar accumulator (using vxorpd for XMM)

    xor %r9, %r9          # j = 0

    # If i < 3, skip vector loop entirely
    cmp $3, %r8
    jl .remainder_only

    # Vector loop: while (j+3 <= i)
.vector_loop:
    mov %r8, %rax
    sub %r9, %rax
    cmp $3, %rax
    jl .remainder_loop

    vmovupd (%rbp, %r9, 8), %ymm2
    vmovupd (%r14, %r9, 8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    add $4, %r9
    jmp .vector_loop

.remainder_loop:
    cmp %r8, %r9
    jg .done_row

.scalar_loop:
    movsd (%rbp, %r9, 8), %xmm2
    mulsd (%r14, %r9, 8), %xmm2
    addsd %xmm2, %xmm1
    inc %r9
    cmp %r8, %r9
    jle .scalar_loop
    jmp .done_row

.remainder_only:
    # i < 3 – pure scalar inner loop
    xor %r9, %r9
.scalar_only_loop:
    cmp %r8, %r9
    jg .done_row
    movsd (%rbp, %r9, 8), %xmm2
    mulsd (%r14, %r9, 8), %xmm2
    addsd %xmm2, %xmm1
    inc %r9
    jmp .scalar_only_loop

.done_row:
    # Reduce vector accumulator to scalar and add to scalar remainder
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm0, %xmm2, %xmm0

    # Sum the two doubles in xmm0
    vmovhlps %xmm0, %xmm0, %xmm2
    addsd %xmm2, %xmm0

    # Add scalar remainder
    addsd %xmm1, %xmm0

    # Store y[i]
    movsd %xmm0, (%r15, %r8, 8)

    inc %r8
    jmp .outer_loop

.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size trmv, .-trmv
