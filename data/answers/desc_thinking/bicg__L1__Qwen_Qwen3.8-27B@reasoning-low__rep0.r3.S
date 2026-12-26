    .globl bicg
    .type bicg, @function
    .size bicg, .-bicg

bicg:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments to callee-saved registers
    movq %rdi, %r12          # r12 = m
    movq %rsi, %r13          # r13 = n
    movq %rdx, %r14          # r14 = A
    movq %rcx, %r15          # r15 = s
    movq %r8,  %rbx          # rbx = q
    movq %r9,  %rdx          # rdx = p
    movq 56(%rsp), %rsi      # rsi = r (7th arg)

    # Initialize row counter early (must be done before any jump to .row_loop)
    xorq %r11, %r11          # r11 = i = 0

    # === Zero s[0..m-1] ===
    vxorps %ymm0, %ymm0, %ymm0
    movq %r15, %r8
    movq %r12, %r10
.zero_vec:
    cmpq $4, %r10
    jb .zero_tail
    vmovupd %ymm0, (%r8)
    addq $32, %r8
    subq $4, %r10
    jmp .zero_vec
.zero_tail:
    jz .row_loop
.zero_tail1:
    movsd %xmm0, (%r8)
    addq $8, %r8
    decq %r10
    jnz .zero_tail1

    # === Main loop over rows ===
.row_loop:
    cmpq %r13, %r11
    jge .done

    # Load r[i] and broadcast to ymm1
    movsd (%rsi, %r11, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Reset dot-product accumulator
    vxorps %ymm0, %ymm0, %ymm0

    # Compute &A[i*m]
    movq %r11, %rax
    imulq %r12, %rax         # rax = i * m
    shlq $3, %rax            # rax = i * m * 8
    lea (%r14, %rax), %rax   # rax = &A[i*m]

    movq %rdx, %rcx          # rcx = p
    movq %r15, %r8           # r8  = s
    movq %r12, %r10          # r10 = remaining elements

    # Vectorized inner loop (4 doubles at a time)
.inner_vec:
    cmpq $4, %r10
    jb .inner_scalar
    vmovupd (%rax), %ymm2
    vmovupd (%rcx), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3   # ymm3 = A[i][j] * p[j]
    vaddpd %ymm3, %ymm0, %ymm0   # ymm0 += ymm3 (dot product)
    vmovupd (%r8), %ymm4
    vmulpd %ymm1, %ymm2, %ymm3   # ymm3 = r[i] * A[i][j]
    vaddpd %ymm3, %ymm4, %ymm4   # ymm4 += ymm3
    vmovupd %ymm4, (%r8)
    addq $32, %rax
    addq $32, %rcx
    addq $32, %r8
    subq $4, %r10
    jmp .inner_vec

    # Scalar tail (0-3 remaining elements)
.inner_scalar:
    jz .horiz_sum
.inner_scalar1:
    movsd (%rax), %xmm2
    movsd (%rcx), %xmm3
    mulsd %xmm2, %xmm3       # xmm3 = p[j] * A[i][j]
    addsd %xmm3, %xmm0       # dot += A[i][j] * p[j]
    mulsd %xmm1, %xmm2       # xmm2 = A[i][j] * r[i]
    movsd (%r8), %xmm4
    addsd %xmm2, %xmm4       # s[j] += r[i] * A[i][j]
    movsd %xmm4, (%r8)
    addq $8, %rax
    addq $8, %rcx
    addq $8, %r8
    decq %r10
    jnz .inner_scalar1

    # Horizontal sum of ymm0 into q[i]
.horiz_sum:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vshufpd $1, %xmm0, %xmm0, %xmm2
    vaddsd %xmm0, %xmm2, %xmm0
    movsd %xmm0, (%rbx, %r11, 8)

    incq %r11
    jmp .row_loop

.done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
