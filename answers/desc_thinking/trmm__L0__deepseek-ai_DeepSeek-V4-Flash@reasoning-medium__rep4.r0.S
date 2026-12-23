    .text
    .globl trmm
    .type trmm, @function
trmm:
    # Prologue: save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save arguments
    mov %rdi, %r12          # m
    mov %rsi, %r13          # n
    mov %rdx, %r14          # A
    mov %rcx, %r15          # B
    movsd %xmm0, %xmm15     # alpha

    # Compute row strides in bytes
    mov %r12, %rax
    shl $3, %rax            # m * 8
    mov %rax, %r11          # A_row_stride
    mov %r13, %rax
    shl $3, %rax            # n * 8
    mov %rax, %rdx          # B_row_stride

    # vector_end = n - (n & 3)
    mov %r13, %rax
    and $3, %rax            # n & 3
    mov %r13, %rcx
    sub %rax, %rcx          # vector_end

    # i = 0
    xor %ebx, %ebx

.L_outer:
    cmp %r12, %rbx          # i >= m?
    jge .L_done

    # j = 0
    xor %edi, %edi

    # Vectorized loop over columns (4 at a time)
    cmp %rcx, %rdi          # j >= vector_end?
    jge .L_scalar_tail

.L_vector_block:
    # Compute B_i_ptr = B + (i*n + j) * 8
    mov %rbx, %rax
    imul %r13, %rax         # i*n
    add %rdi, %rax          # i*n + j
    shl $3, %rax
    add %r15, %rax
    mov %rax, %r8           # store B_i_ptr

    # Load accumulator = B[i][j..j+3]
    vmovupd (%r8), %ymm0

    # Initialize A_ptr and B_ptr for k = i+1
    # A_ptr = A + ((i+1)*m + i) * 8
    mov %rbx, %rax
    inc %rax                # i+1
    imul %r12, %rax         # (i+1)*m
    add %rbx, %rax          # (i+1)*m + i
    shl $3, %rax
    add %r14, %rax
    mov %rax, %r9

    # B_ptr = B + ((i+1)*n + j) * 8
    mov %rbx, %rax
    inc %rax
    imul %r13, %rax         # (i+1)*n
    add %rdi, %rax          # + j
    shl $3, %rax
    add %r15, %rax
    mov %rax, %r10

    # k = i+1
    mov %rbx, %rsi
    inc %rsi
    cmp %r12, %rsi
    jge .L_scale_store

.L_k_loop_vec:
    vmovsd (%r9), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmovupd (%r10), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    add %r11, %r9           # A_ptr += A_row_stride
    add %rdx, %r10          # B_ptr += B_row_stride
    inc %rsi
    cmp %r12, %rsi
    jl .L_k_loop_vec

.L_scale_store:
    # Multiply accumulator by alpha
    vbroadcastsd %xmm15, %ymm3
    vmulpd %ymm0, %ymm3, %ymm0
    vmovupd %ymm0, (%r8)    # store result

    # j += 4
    add $4, %rdi
    cmp %rcx, %rdi
    jl .L_vector_block

.L_scalar_tail:
    # Scalar loop for remaining columns
    cmp %r13, %rdi
    jge .L_next_i

.L_scalar_loop:
    # Compute B_i_ptr and save
    mov %rbx, %rax
    imul %r13, %rax         # i*n
    add %rdi, %rax
    shl $3, %rax
    add %r15, %rax
    mov %rax, %r8

    # sum = B[i][j]
    vmovsd (%r8), %xmm0

    # Initialize A_ptr and B_ptr for k = i+1
    mov %rbx, %rax
    inc %rax
    imul %r12, %rax         # (i+1)*m
    add %rbx, %rax          # + i
    shl $3, %rax
    add %r14, %rax
    mov %rax, %r9

    mov %rbx, %rax
    inc %rax
    imul %r13, %rax         # (i+1)*n
    add %rdi, %rax          # + j
    shl $3, %rax
    add %r15, %rax
    mov %rax, %r10

    # k = i+1
    mov %rbx, %rsi
    inc %rsi
    cmp %r12, %rsi
    jge .L_scalar_scale

.L_scalar_k_loop:
    vmovsd (%r9), %xmm1     # a = A[k][i]
    vmovsd (%r10), %xmm2    # b = B[k][j]
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    add %r11, %r9
    add %rdx, %r10
    inc %rsi
    cmp %r12, %rsi
    jl .L_scalar_k_loop

.L_scalar_scale:
    vmulsd %xmm15, %xmm0, %xmm0 # sum *= alpha
    vmovsd %xmm0, (%r8)     # store back

    inc %rdi
    cmp %r13, %rdi
    jl .L_scalar_loop

.L_next_i:
    inc %rbx
    jmp .L_outer

.L_done:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size trmm, .-trmm
