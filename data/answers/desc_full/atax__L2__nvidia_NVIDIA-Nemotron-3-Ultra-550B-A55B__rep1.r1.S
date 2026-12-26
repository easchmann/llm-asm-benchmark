.section .text
.globl atax
.type atax, @function
atax:
    # Arguments per System V AMD64 ABI:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    
    # Save callee-saved registers we'll use
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r14          # r14 = m (rows)
    mov %rsi, %r15          # r15 = n (cols)
    mov %rdx, %r12          # r12 = A base
    mov %rcx, %r13          # r13 = x base
    # r8 = y base
    # r9 = tmp base

    # Compute row stride in bytes: n * 8
    lea (%r15, %r15, 3), %rbp   # rbp = n * 4
    shl $1, %rbp                # rbp = n * 8 (row_stride)

    # Initialize y to zero
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax              # j = 0
    cmp $4, %r15
    jl .init_y_scalar
.init_y_vec:
    lea -4(%r15), %rdi          # rdi = n - 4
    cmp %rdi, %rax
    ja .init_y_scalar
    vmovupd %ymm0, (%r8, %rax, 8)
    add $4, %rax
    jmp .init_y_vec
.init_y_scalar:
    cmp %r15, %rax
    jge .init_y_done
    vxorpd %xmm1, %xmm1, %xmm1
    vmovsd %xmm1, (%r8, %rax, 8)
    inc %rax
    jmp .init_y_scalar
.init_y_done:

    # Outer loop over rows i = 0..m-1
    xor %rdi, %rdi              # rdi = row index i = 0
    mov %r12, %rsi              # rsi = current row pointer (A + i * row_stride)
    mov %r9, %rdx               # rdx = tmp pointer

.outer_loop:
    cmp %r14, %rdi
    jge .outer_done

    # Compute tmp[i] = dot(row_i, x)
    vxorpd %ymm1, %ymm1, %ymm1   # vector accumulator
    vxorpd %xmm4, %xmm4, %xmm4   # scalar accumulator
    xor %rax, %rax               # j = 0

    cmp $4, %r15
    jl .dot_scalar
.dot_vec_loop:
    lea -4(%r15), %rbx          # rbx = n - 4
    cmp %rbx, %rax
    ja .dot_scalar
    vmovupd (%rsi, %rax, 8), %ymm2
    vmovupd (%r13, %rax, 8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    add $4, %rax
    jmp .dot_vec_loop

.dot_scalar:
    cmp %r15, %rax
    jge .dot_done
    vmovsd (%rsi, %rax, 8), %xmm2
    vmulsd (%r13, %rax, 8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm4, %xmm4
    inc %rax
    jmp .dot_scalar

.dot_done:
    # Horizontal sum of ymm1 into xmm4
    vextractf128 $1, %ymm1, %xmm5
    vaddpd %xmm5, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm4, %xmm4

    # Store tmp[i]
    vmovsd %xmm4, (%rdx)
    add $8, %rdx

    # Update y: y += tmp[i] * row_i
    vbroadcastsd %xmm4, %ymm5
    xor %rax, %rax               # j = 0

    cmp $4, %r15
    jl .update_scalar
.update_vec_loop:
    lea -4(%r15), %rbx          # rbx = n - 4
    cmp %rbx, %rax
    ja .update_scalar
    vmovupd (%rsi, %rax, 8), %ymm2
    vmovupd (%r8, %rax, 8), %ymm0
    vmulpd %ymm5, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r8, %rax, 8)
    add $4, %rax
    jmp .update_vec_loop

.update_scalar:
    cmp %r15, %rax
    jge .update_done
    vmovsd (%rsi, %rax, 8), %xmm2
    vmulsd %xmm4, %xmm2, %xmm2
    vaddsd (%r8, %rax, 8), %xmm2, %xmm2
    vmovsd %xmm2, (%r8, %rax, 8)
    inc %rax
    jmp .update_scalar

.update_done:
    # Next row
    inc %rdi
    add %rbp, %rsi              # advance row pointer by row_stride
    jmp .outer_loop

.outer_done:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size atax, .-atax
