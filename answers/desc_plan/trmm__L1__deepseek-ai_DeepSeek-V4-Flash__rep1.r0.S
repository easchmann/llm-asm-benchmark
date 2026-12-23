    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save alpha in xmm15
    vmovsd %xmm0, %xmm15

    # Move arguments to callee-saved registers
    movq %rdi, %r12        # m
    movq %rsi, %r13        # n
    movq %rdx, %r14        # A base
    movq %rcx, %r15        # B base

    # Precompute byte strides
    # m*8 for row stride in A and B row-major
    leaq (,%r12,8), %rax   # m*8
    pushq %rax             # save m*8 on stack

    # n*8 for B row stride
    leaq (,%r13,8), %rbx   # n*8
    pushq %rbx             # save n*8 on stack

    # Outer loop over i (0 to m-1)
    xorq %rcx, %rcx        # i = 0
.Louter_loop:
    cmpq %r12, %rcx        # if (i >= m) break
    jge .Ldone

    # Compute B_row_i = B + i*n*8
    movq %rcx, %rdx
    imulq 8(%rsp), %rdx    # i * (n*8)
    addq %r15, %rdx        # B_row_i

    # Compute A_col_base = A + i*8 (address of A[0][i])
    leaq (%r14,%rcx,8), %r8  # A_col_base

    # Vector loop over j, processing 4 columns at a time
    xorq %rsi, %rsi        # j = 0
.Lvec_j_loop:
    leaq 3(%rsi), %rax
    cmpq %r13, %rax        # if (j+3 >= n) exit vector loop
    jge .Ltail_j_loop

    # Load original B[i][j..j+3] into ymm0
    vmovupd (%rdx,%rsi,8), %ymm0

    # Inner k loop: sum over k=i+1 to m-1
    leaq 1(%rcx), %r9      # k = i+1
    cmpq %r12, %r9         # if (k >= m) skip inner loop
    jge .Lvec_after_k

.Lvec_k_loop:
    # Calculate address of A[k][i] = A_col_base + k*m*8
    movq %r9, %rax
    imulq 0(%rsp), %rax    # k * (m*8)
    addq %r8, %rax         # address of A[k][i]

    # Load scalar A[k][i] and broadcast to ymm1
    vbroadcastsd (%rax), %ymm1

    # Calculate address of B[k][j] = B + k*n*8 + j*8
    movq %r9, %rax
    imulq 8(%rsp), %rax    # k * (n*8)
    addq %r15, %rax
    addq %rsi, %rax        # + j (no *8 because we add byte offsets)
    shlq $3, %rax          # *8

    # Load B[k][j..j+3] and FMA: ymm0 += ymm1 * B_k
    vmovupd (%rax), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    incq %r9
    cmpq %r12, %r9
    jl .Lvec_k_loop

.Lvec_after_k:
    # Multiply by alpha (broadcast)
    vbroadcastsd %xmm15, %ymm1
    vmulpd %ymm1, %ymm0, %ymm0

    # Store result to B[i][j..j+3]
    vmovupd %ymm0, (%rdx,%rsi,8)

    addq $4, %rsi          # j += 4
    jmp .Lvec_j_loop

# Scalar tail for remaining columns
.Ltail_j_loop:
    cmpq %r13, %rsi
    jge .Lnext_i

    # Scalar sum = B[i][j]
    movq %rsi, %rax
    movq %rdx, %r11        # B_row_i
    movsd (%r11,%rax,8), %xmm0

    # Inner k loop
    leaq 1(%rcx), %r9      # k = i+1
    cmpq %r12, %r9
    jge .Ltail_after_k

.Ltail_k_loop:
    # Address of A[k][i]
    movq %r9, %rbx
    imulq 0(%rsp), %rbx    # k * (m*8)
    addq %r8, %rbx
    vmovsd (%rbx), %xmm1   # A[k][i]

    # Address of B[k][j]
    movq %r9, %rbx
    imulq 8(%rsp), %rbx    # k * (n*8)
    addq %r15, %rbx
    shlq $3, %rbx
    addq %rsi, %rbx
    shlq $3, %rbx
    vmovsd (%rbx), %xmm2   # B[k][j]

    vfmadd231sd %xmm1, %xmm2, %xmm0

    incq %r9
    cmpq %r12, %r9
    jl .Ltail_k_loop

.Ltail_after_k:
    # sum *= alpha
    vmulsd %xmm15, %xmm0, %xmm0

    # store B[i][j] = sum
    movq %rsi, %rax
    movq %rdx, %r11
    vmovsd %xmm0, (%r11,%rax,8)

    incq %rsi
    jmp .Ltail_j_loop

.Lnext_i:
    incq %rcx              # i++
    jmp .Louter_loop

.Ldone:
    # Clean up stack (remove saved strides)
    addq $16, %rsp

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size trmm, .-trmm
