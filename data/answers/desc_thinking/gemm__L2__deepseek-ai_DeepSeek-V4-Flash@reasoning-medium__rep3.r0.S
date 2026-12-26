.text
.globl gemm
.type gemm, @function

gemm:
    # Prologue: save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $16, %rsp

    # Move arguments to callee-saved registers
    movq %rdi, %r12        # r12 = ni
    movq %rsi, %r13        # r13 = nj
    movq %rdx, %r14        # r14 = nk
    movq %rcx, %r15        # r15 = C
    movq %r8, %rbx         # rbx = A
    movq %r9, %rbp         # rbp = B

    # Broadcast alpha and beta to all lanes of ymm8, ymm9
    vbroadcastsd %xmm8, %ymm8   # ymm8 = alpha (4 doubles)
    vbroadcastsd %xmm9, %ymm9   # ymm9 = beta  (4 doubles)

    # Precompute strides
    imulq $8, %r13, %r10   # r10 = nj * 8
    imulq $8, %r14, %r11   # r11 = nk * 8

    # Outer loop over i (rows of C)
    xor %esi, %esi         # i = 0
.Li_loop:
    cmpq %r12, %rsi
    jge .Ldone

    # c_row = C + i * (nj*8)
    movq %rsi, %rax
    imulq %r10, %rax
    leaq (%r15,%rax), %rdx   # rdx = c_row base

    # a_row = A + i * (nk*8)
    movq %rsi, %rax
    imulq %r11, %rax
    leaq (%rbx,%rax), %r9    # r9 = a_row base

    # Scale current C row by beta
    movq %rdx, %r8           # r8 = working pointer
    movq %r13, %rcx          # rcx = nj (count)
    cmpq $4, %rcx
    jl  .Lscale_scalar
.Lscale_vec:
    vmovupd (%r8), %ymm0
    vmulpd %ymm8, %ymm0, %ymm0
    vmovupd %ymm0, (%r8)
    addq $32, %r8
    subq $4, %rcx
    cmpq $4, %rcx
    jge .Lscale_vec
.Lscale_scalar:
    testq %rcx, %rcx
    jz .Lscale_done
.Lscale_scalar_loop:
    vmovsd (%r8), %xmm0
    vmulsd %xmm9, %xmm0, %xmm0
    vmovsd %xmm0, (%r8)
    addq $8, %r8
    decq %rcx
    jnz .Lscale_scalar_loop
.Lscale_done:

    # Save c_row base on stack (to reuse inside k loop)
    movq %rdx, 0(%rsp)

    # Loop over k (inner dimension)
    xor %edi, %edi           # k = 0
.Lk_loop:
    cmpq %r14, %rdi
    jge .Lk_done

    # a = A[i][k] * alpha   (scalar)
    vmovsd (%r9), %xmm0
    vmulsd %xmm8, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm1   # ymm1 = broadcast of a

    # B_row = B + k * (nj*8)
    movq %rdi, %rax
    imulq %r10, %rax
    leaq (%rbp,%rax), %r8   # r8 = B_row

    # Inner loop over j (columns) – vectorised
    movq 0(%rsp), %rdx      # rdx = C row base (reset each k)
    movq %r13, %rcx         # rcx = nj (count)
    cmpq $4, %rcx
    jl  .Lk_scalar
.Lk_vec:
    vmovupd (%rdx), %ymm0   # C[i][j..j+3]
    vmovupd (%r8), %ymm2    # B[k][j..j+3]
    vmulpd %ymm1, %ymm2, %ymm2   # a * B
    vaddpd %ymm2, %ymm0, %ymm0   # + C
    vmovupd %ymm0, (%rdx)
    addq $32, %rdx
    addq $32, %r8
    subq $4, %rcx
    cmpq $4, %rcx
    jge .Lk_vec
.Lk_scalar:
    testq %rcx, %rcx
    jz .Lk_inner_done
.Lk_scalar_loop:
    vmovsd (%rdx), %xmm2   # C[i][j]
    vmovsd (%r8), %xmm3    # B[k][j]
    vmulsd %xmm0, %xmm3, %xmm3   # a * B
    vaddsd %xmm3, %xmm2, %xmm2   # + C
    vmovsd %xmm2, (%rdx)
    addq $8, %rdx
    addq $8, %r8
    decq %rcx
    jnz .Lk_scalar_loop
.Lk_inner_done:

    # Advance a_row pointer and k
    addq $8, %r9
    incq %rdi
    jmp .Lk_loop
.Lk_done:

    # Next i
    incq %rsi
    jmp .Li_loop

.Ldone:
    vzeroupper
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemm, .-gemm
