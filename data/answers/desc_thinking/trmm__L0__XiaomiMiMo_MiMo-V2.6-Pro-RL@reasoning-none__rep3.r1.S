    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rcx, %rbx         # rbx = A
    movq %r8, %r15          # r15 = B
    movq %rdi, %r10         # r10 = m
    movq %rsi, %r14         # r14 = n

    # Stride in bytes
    imulq $8, %rdi, %r12    # r12 = m * 8
    imulq $8, %rsi, %r11    # r11 = n * 8

    # Broadcast alpha to ymm15
    vmovddup %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm15, %ymm15

    xorq %r13, %r13         # i = 0

.L_loop_i:
    cmpq %r13, %r10
    jle .L_done

    # Row pointers
    movq %r13, %rcx
    imulq %r11, %rcx
    addq %r15, %rcx         # rcx = &B[i]
    leaq (%rcx, %r11), %r8  # r8  = &B[i+1]

    # &A[i+1][i]
    movq %r13, %rdx
    incq %rdx
    imulq %r12, %rdx
    leaq (%rdx, %r13, 8), %rdx
    addq %rbx, %rdx         # rdx = &A[i+1][i]

    # k count
    movq %r10, %rsi
    subq %r13, %rsi
    decq %rsi               # rsi = k_count

    xorq %rdi, %rdi         # j_byte_offset = 0

.L_vec_simd:
    movq %r11, %rax
    subq $32, %rax
    cmpq %rax, %rdi
    jg .L_iter_scalar

    vmovupd (%rcx, %rdi), %ymm1

    testq %rsi, %rsi
    jz .L_store_simd

    movq %rdx, %r9
    movq %r8, %r10
    addq %rdi, %r10
    movq %rsi, %rbp

.L_k_simd:
    vmovsd (%r9), %xmm0
    vfmadd231pd (%r10), %ymm0, %ymm1
    addq %r12, %r9
    addq %r11, %r10
    decq %rbp
    jnz .L_k_simd

.L_store_simd:
    vmulpd %ymm15, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx, %rdi)
    addq $32, %rdi
    jmp .L_vec_simd

.L_iter_scalar:
    cmpq %r11, %rdi
    jge .L_next_i

    vmovsd (%rcx, %rdi), %xmm1

    testq %rsi, %rsi
    jz .L_store_scalar

    movq %rdx, %r9
    movq %r8, %r10
    addq %rdi, %r10
    movq %rsi, %rbp

.L_k_scalar:
    vmovsd (%r9), %xmm0
    vfmadd231sd (%r10), %xmm0, %xmm1
    addq %r12, %r9
    addq %r11, %r10
    decq %rbp
    jnz .L_k_scalar

.L_store_scalar:
    vmulsd %xmm15, %xmm1, %xmm1
    vmovsd %xmm1, (%rcx, %rdi)
    addq $8, %rdi
    jmp .L_iter_scalar

.L_next_i:
    incq %r13
    jmp .L_loop_i

.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
