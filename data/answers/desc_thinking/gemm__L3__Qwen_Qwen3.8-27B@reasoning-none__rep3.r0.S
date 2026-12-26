    .text
    .globl gemm
    .type gemm, @function

gemm:
    # Arguments (System V x86-64):
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rcx = C
    # %r8  = A
    # %r9  = B

    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r10
    push %r11
    mov %rsp, %rbp

    # Set up registers for loops
    mov %rdi, %r12   # ni
    mov %rsi, %r13   # nj
    mov %rdx, %r14   # nk
    mov %rcx, %r15   # C pointer
    mov %r8, %rbx    # A pointer
    mov %r9, %r10    # B pointer

    # Check sizes, return early if any is 0
    test %r12, %r12
    jz .Ldone
    test %r13, %r13
    jz .Ldone
    test %r14, %r14
    jz .Ldone

    # Outer loop: i from 0 to ni-1
    mov $0, %rcx

.Lloop_i:
    cmp %r12, %rcx
    jge .Lend_i

    # Middle loop: j from 0 to nj-1
    mov $0, %rdx

.Lloop_j:
    cmp %r13, %rdx
    jge .Lend_j

    # Compute C[i][j] = beta * C[i][j] + alpha * dot(A[i,:], B[:,j])

    # Load and scale C[i][j] by beta
    # C index: i * nj + j
    mov %r13, %r11
    imul %rcx, %r11    # r11 = i * nj
    add %rdx, %r11     # r11 = i * nj + j
    movsd (%r15,%r11,8), %xmm2
    mulsd %xmm1, %xmm2  # xmm2 = beta * C[i][j]

    # Compute dot product
    xorpd %xmm3, %xmm3

    mov $0, %rsi  # k = 0

.Lloop_k:
    cmp %r14, %rsi
    jge .Lend_k

    # Load A[i][k]: index = i * nk + k
    mov %r14, %r11
    imul %rcx, %r11    # r11 = i * nk
    add %rsi, %r11     # r11 = i * nk + k
    movsd (%rbx,%r11,8), %xmm4

    # Load B[k][j]: index = k * nj + j
    mov %r13, %r11
    imul %rsi, %r11    # r11 = k * nj
    add %rdx, %r11     # r11 = k * nj + j
    movsd (%r10,%r11,8), %xmm5

    # Multiply and accumulate
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3

    inc %rsi
    jmp .Lloop_k

.Lend_k:
    # Scale dot product by alpha
    mulsd %xmm0, %xmm3

    # Add to scaled C
    addsd %xmm3, %xmm2

    # Store back to C[i][j]
    mov %r13, %r11
    imul %rcx, %r11
    add %rdx, %r11
    movsd %xmm2, (%r15,%r11,8)

    inc %rdx
    jmp .Lloop_j

.Lend_j:
    inc %rcx
    jmp .Lloop_i

.Lend_i:
.Ldone:
    mov %rbp, %rsp
    pop %r11
    pop %r10
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size gemm, .-gemm
