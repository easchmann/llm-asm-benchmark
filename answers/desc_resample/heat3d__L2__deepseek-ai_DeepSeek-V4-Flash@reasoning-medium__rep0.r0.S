    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    # Prologue: save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save arguments in callee-saved registers
    mov %rdi, %rbp      # tsteps
    mov %rdx, %rbx      # A base
    mov %rcx, %r15      # B base

    # Compute n^2 and n-2
    mov %rsi, %rax      # n
    imul %rsi, %rax     # n*n
    mov %rax, %r8       # r8 = n^2
    lea -2(%rsi), %r9   # r9 = n-2 (number of interior points per dim)

    # Compute byte offsets
    lea (,%r8,8), %r10  # r10 = n^2 * 8 (stride for i dimension)
    lea (,%rsi,8), %r11 # r11 = n * 8    (stride for j dimension)

    # Main time-step loop
.Ltstep:
    cmp $0, %rbp
    je .Ldone

    # ------------------- Update B from A -------------------
    mov $1, %r12        # i = 1
.Li_loop_B:
    cmp %r9, %r12
    jg .Li_done_B
    # i * n^2 * 8
    mov %r12, %rax
    imul %r10, %rax
    mov %rax, %r14      # r14 = i * n^2 * 8
    mov $1, %r13        # j = 1
.Lj_loop_B:
    cmp %r9, %r13
    jg .Lj_done_B
    # offset = r14 + j * n * 8 + 8   (for k=1)
    mov %r13, %rax
    imul %r11, %rax
    add %r14, %rax
    add $8, %rax
    # set source pointer (A) and destination pointer (B)
    mov %rbx, %rdx
    add %rax, %rdx      # rdx = A + offset
    mov %r15, %rcx
    add %rax, %rcx      # rcx = B + offset
    # k loop counter = n-2
    mov %r9, %rsi
.Lk_loop_B:
    test %rsi, %rsi
    jle .Lk_done_B
    # Compute sum = 2*center + sum of six neighbors
    movsd (%rdx), %xmm0     # center
    addsd %xmm0, %xmm0      # 2*center
    # neighbor (i-1, j, k)
    mov %rdx, %rax
    sub %r10, %rax
    movsd (%rax), %xmm1
    addsd %xmm1, %xmm0
    # neighbor (i+1, j, k)
    mov %rdx, %rax
    add %r10, %rax
    movsd (%rax), %xmm1
    addsd %xmm1, %xmm0
    # neighbor (i, j-1, k)
    mov %rdx, %rax
    sub %r11, %rax
    movsd (%rax), %xmm1
    addsd %xmm1, %xmm0
    # neighbor (i, j+1, k)
    mov %rdx, %rax
    add %r11, %rax
    movsd (%rax), %xmm1
    addsd %xmm1, %xmm0
    # neighbor (i, j, k-1)
    movsd -8(%rdx), %xmm1
    addsd %xmm1, %xmm0
    # neighbor (i, j, k+1)
    movsd 8(%rdx), %xmm1
    addsd %xmm1, %xmm0
    # multiply by 0.125
    mulsd .Lfactor(%rip), %xmm0
    movsd %xmm0, (%rcx)     # B[idx] = sum * 0.125
    # advance pointers
    add $8, %rdx
    add $8, %rcx
    dec %rsi
    jnz .Lk_loop_B
.Lk_done_B:
    inc %r13
    jmp .Lj_loop_B
.Lj_done_B:
    inc %r12
    jmp .Li_loop_B
.Li_done_B:

    # ------------------- Update A from B -------------------
    mov $1, %r12        # i = 1
.Li_loop_A:
    cmp %r9, %r12
    jg .Li_done_A
    mov %r12, %rax
    imul %r10, %rax
    mov %rax, %r14      # r14 = i * n^2 * 8
    mov $1, %r13        # j = 1
.Lj_loop_A:
    cmp %r9, %r13
    jg .Lj_done_A
    mov %r13, %rax
    imul %r11, %rax
    add %r14, %rax
    add $8, %rax
    # source pointer (B), destination pointer (A)
    mov %r15, %rdx
    add %rax, %rdx
    mov %rbx, %rcx
    add %rax, %rcx
    # k loop counter
    mov %r9, %rsi
.Lk_loop_A:
    test %rsi, %rsi
    jle .Lk_done_A
    # Same stencil but reading from B, writing to A
    movsd (%rdx), %xmm0
    addsd %xmm0, %xmm0
    mov %rdx, %rax
    sub %r10, %rax
    movsd (%rax), %xmm1
    addsd %xmm1, %xmm0
    mov %rdx, %rax
    add %r10, %rax
    movsd (%rax), %xmm1
    addsd %xmm1, %xmm0
    mov %rdx, %rax
    sub %r11, %rax
    movsd (%rax), %xmm1
    addsd %xmm1, %xmm0
    mov %rdx, %rax
    add %r11, %rax
    movsd (%rax), %xmm1
    addsd %xmm1, %xmm0
    movsd -8(%rdx), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%rdx), %xmm1
    addsd %xmm1, %xmm0
    mulsd .Lfactor(%rip), %xmm0
    movsd %xmm0, (%rcx)     # A[idx] = sum * 0.125
    add $8, %rdx
    add $8, %rcx
    dec %rsi
    jnz .Lk_loop_A
.Lk_done_A:
    inc %r13
    jmp .Lj_loop_A
.Lj_done_A:
    inc %r12
    jmp .Li_loop_A
.Li_done_A:

    dec %rbp
    jmp .Ltstep

.Ldone:
    # Epilogue
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .section .rodata
    .align 8
.Lfactor:
    .double 0.125
    .size heat3d, . - heat3d
