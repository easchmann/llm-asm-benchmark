.section .text
.globl atax
.type atax, @function
atax:
    push %rbp
    push %r12
    push %r13

    # Arguments:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    mov %rdi, %r10          # m -> r10 (outer loop counter)
    mov %rsi, %r11          # n -> r11
    mov %rcx, %rsi          # x base -> rsi
    # rdx = A base
    # r8  = y base
    # r9  = tmp base

    # Compute n_minus_4 = n - 4 (for vector loop bound)
    mov %r11, %r13
    sub $4, %r13            # r13 = n - 4

    # Initialize y to zero
    vxorpd %ymm0, %ymm0, %ymm0
    mov %r8, %rdi           # y base in rdi for zeroing
    xor %rcx, %rcx          # j = 0
    cmp $4, %r11
    jl .init_y_scalar
.init_y_vec:
    cmp %r13, %rcx
    ja .init_y_scalar
    vmovupd %ymm0, (%rdi, %rcx, 8)
    add $4, %rcx
    jmp .init_y_vec
.init_y_scalar:
    cmp %r11, %rcx
    jge .init_y_done
    vxorpd %xmm1, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi, %rcx, 8)
    inc %rcx
    jmp .init_y_scalar
.init_y_done:

    # Initialize row pointer and tmp pointer
    mov %rdx, %rax          # current row pointer = A base
    mov %r9, %rdi           # tmp pointer = tmp base

.outer_loop:
    test %r10, %r10
    jz .outer_done

    # Dot product: tmp_i = row * x
    vxorpd %ymm1, %ymm1, %ymm1   # vector accumulator
    vxorpd %xmm4, %xmm4, %xmm4   # scalar accumulator
    xor %rcx, %rcx               # j = 0

    cmp $4, %r11
    jl .dot_scalar
.dot_vec_loop:
    cmp %r13, %rcx
    ja .dot_scalar
    vmovupd (%rax, %rcx, 8), %ymm2
    vmovupd (%rsi, %rcx, 8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    add $4, %rcx
    jmp .dot_vec_loop

.dot_scalar:
    cmp %r11, %rcx
    jge .dot_done
    vmovsd (%rax, %rcx, 8), %xmm2
    vmulsd (%rsi, %rcx, 8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm4, %xmm4
    inc %rcx
    jmp .dot_scalar

.dot_done:
    # Horizontal sum of ymm1 into xmm4
    vextractf128 $1, %ymm1, %xmm5
    vaddpd %xmm5, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm4, %xmm4

    # Store tmp_i
    vmovsd %xmm4, (%rdi)
    add $8, %rdi

    # Update y: y += tmp_i * row
    vbroadcastsd %xmm4, %ymm5
    xor %rcx, %rcx

    cmp $4, %r11
    jl .update_scalar
.update_vec_loop:
    cmp %r13, %rcx
    ja .update_scalar
    vmovupd (%rax, %rcx, 8), %ymm2
    vmovupd (%r8, %rcx, 8), %ymm0
    vmulpd %ymm5, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r8, %rcx, 8)
    add $4, %rcx
    jmp .update_vec_loop

.update_scalar:
    cmp %r11, %rcx
    jge .update_done
    vmovsd (%rax, %rcx, 8), %xmm2
    vmulsd %xmm4, %xmm2, %xmm2
    vaddsd (%r8, %rcx, 8), %xmm2, %xmm2
    vmovsd %xmm2, (%r8, %rcx, 8)
    inc %rcx
    jmp .update_scalar

.update_done:

    # Next row
    add %r12, %rax
    dec %r10
    jnz .outer_loop

.outer_done:
    vzeroupper
    pop %r13
    pop %r12
    pop %rbp
    ret

.size atax, .-atax
