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

    # Outer loop: for (i = 0; i < n; i++)
    xor %r8, %r8          # i = 0
    test %r12, %r12
    jz .done              # if n == 0 (should not happen, but safe)

.outer_loop:
    # Check if i == n
    cmp %r12, %r8
    jge .done

    # Compute row pointer: L_row = L + i*n
    mov %r8, %rax
    imul %r12, %rax       # rax = i * n
    lea (%r13, %rax, 8), %rbp   # rbp = L + i*n*8

    # Initialize accumulator vector to 0.0
    vxorpd %ymm0, %ymm0, %ymm0  # vector accumulator (for vector loop)
    xorpd %xmm1, %xmm1, %xmm1   # scalar accumulator for remainder

    # Inner loop over j from 0 to i
    xor %r9, %r9          # j = 0

    # Check if i >= 3 to use vector loop (at least 4 elements)
    cmp $3, %r8
    jl .remainder_only    # if i < 3, only scalar

    # Vector loop: while (j+3 <= i)
    mov %r8, %rax
    sub %r9, %rax         # rax = i - j
    cmp $3, %rax
    jl .remainder_loop    # if i - j < 3, go to remainder

.vector_loop:
    # Load 4 doubles from L row at offset j
    vmovupd (%rbp, %r9, 8), %ymm2
    # Load 4 doubles from x at offset j
    vmovupd (%r14, %r9, 8), %ymm3
    # Multiply and add
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    # j += 4
    add $4, %r9
    mov %r8, %rax
    sub %r9, %rax
    cmp $3, %rax
    jge .vector_loop

.remainder_loop:
    # Scalar remainder: while (j <= i)
    cmp %r8, %r9
    jg .done_row

.scalar_loop:
    # acc = acc + L[j] * x[j]
    movsd (%rbp, %r9, 8), %xmm2
    mulsd (%r14, %r9, 8), %xmm2
    addsd %xmm2, %xmm1

    inc %r9
    cmp %r8, %r9
    jle .scalar_loop

.done_row:
    # Reduce vector accumulator to scalar and add to scalar remainder
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm0, %xmm2, %xmm0

    # Now sum the two doubles in xmm0
    vmovhlps %xmm0, %xmm0, %xmm2  # copy upper 64 bits
    addsd %xmm2, %xmm0

    # Add scalar remainder
    addsd %xmm1, %xmm0

    # Store y[i] = acc
    movsd %xmm0, (%r15, %r8, 8)

    # i++ and continue outer loop
    inc %r8
    jmp .outer_loop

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

.done:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size trmv, .-trmv
