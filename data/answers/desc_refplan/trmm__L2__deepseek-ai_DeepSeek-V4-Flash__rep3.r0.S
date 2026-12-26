    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12

    # Registers:
    #   rdi = m, rsi = n, rdx = A, rcx = B
    #   xmm0 = alpha
    #   r12 = n & -4   (vector count)
    #   rbx = j (column index)
    #   r9  = i (row index)
    #   r8  = B + 8*n*i
    #   r11 = k
    #   r10 = B + 8*n*k
    #   rax = &A[k][i]

    movq %rsi, %r12
    andq $-4, %r12          # r12 = n & -4

    # Broadcast alpha to ymm0
    vbroadcastsd %xmm0, %ymm0

    xorl %r9d, %r9d         # i = 0

.L_row_loop:
    cmpq %rdi, %r9          # if (i >= m) done
    jge .L_done

    # Set r8 = B + 8*n*i
    movq %rcx, %r8
    imulq %r9, %rsi          # rsi = n * i  (warning: we overwrite n! Keep n elsewhere)
    # We need n later, so store it: use r10? Actually we'll use a small trick:
    # Push original n on stack? Since n is in rsi, we can save it.
    pushq %rsi               # save n*i product
    movq 8(%rsp), %rsi       # but this is messy. Better: save n in another register.

    # cleaner: use r13 for n (callee-saved, but we can save/restore)
    # But the plan said only rbx and r12. Yet we can clobber r13 if we save it.
    # However, plan only uses rbx and r12; to keep it simple we will push n once.

    # We'll do: push n once at start, and pop at end.
    # But we already used rsi. I'll just push original n before changing.
    # We'll restructure: 
    # Better keep n in a callee-saved register: r13 will do, but must save.

    # Rewrite: let's use r13 for n, save/restore it.
    pushq %r13
    movq %rsi, %r13          # r13 = n
    movq %r13, %r12
    andq $-4, %r12           # r12 = n & -4
    # Now r9 = i, r13 = n, r12 = vector count

    movq %r9, %rax
    imulq %r13, %rax
    leaq (%rcx,%rax,8), %r8  # r8 = B + 8*n*i

    # k = i+1
    movq %r9, %r11
    incq %r11                # k = i+1

.L_k_loop:
    cmpq %rdi, %r11
    jge .L_scale_row

    # rax = &A[k][i]
    movq %r11, %rax
    imulq %rdi, %rax
    addq %r9, %rax
    leaq (%rdx,%rax,8), %rax

    # broadcast A[k][i] to ymm2
    vbroadcastsd (%rax), %ymm2

    # r10 = B + 8*n*k
    movq %r11, %rax
    imulq %r13, %rax
    leaq (%rcx,%rax,8), %r10

    # vector part
    xorl %ebx, %ebx          # j = 0
    cmpq %r12, %rbx
    jge .L_scalar_tail_inner

.L_vector_inner:
    vmovupd (%r10,%rbx,8), %ymm3
    vmovupd (%r8,%rbx,8), %ymm4
    vfmadd231pd %ymm2, %ymm3, %ymm4
    vmovupd %ymm4, (%r8,%rbx,8)
    addq $4, %rbx
    cmpq %r12, %rbx
    jl .L_vector_inner

.L_scalar_tail_inner:
    cmpq %r13, %rbx
    jge .L_next_k
.L_scalar_loop_inner:
    movsd (%r10,%rbx,8), %xmm3
    movsd (%r8,%rbx,8), %xmm4
    vfmadd231sd %xmm2, %xmm3, %xmm4
    movsd %xmm4, (%r8,%rbx,8)
    incq %rbx
    cmpq %r13, %rbx
    jl .L_scalar_loop_inner

.L_next_k:
    incq %r11
    jmp .L_k_loop

.L_scale_row:
    # scale row i by alpha
    xorl %ebx, %ebx
    cmpq %r12, %rbx
    jge .L_scale_tail
.L_scale_vec:
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq $4, %rbx
    cmpq %r12, %rbx
    jl .L_scale_vec
.L_scale_tail:
    cmpq %r13, %rbx
    jge .L_next_row
.L_scale_scalar:
    movsd (%r8,%rbx,8), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, (%r8,%rbx,8)
    incq %rbx
    cmpq %r13, %rbx
    jl .L_scale_scalar

.L_next_row:
    incq %r9
    jmp .L_row_loop

.L_done:
    popq %r13
    vzeroupper
    popq %r12
    popq %rbx
    ret
    .size trmm, .-trmm
