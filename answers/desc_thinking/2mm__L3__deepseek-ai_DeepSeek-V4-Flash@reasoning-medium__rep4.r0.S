    .text
    .globl mm2
mm2:
    # Save callee-saved registers (we use r12-r15, rbx, rbp)
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbx
    push %rbp

    # Load pointer arguments from stack (after 6 pushes, offset from rsp)
    # B is at 56(%rsp), C at 64(%rsp), D at 72(%rsp)
    mov 56(%rsp), %rax   # B
    mov 64(%rsp), %rcx   # C
    mov 72(%rsp), %rdx   # D
    sub $32, %rsp        # allocate 32 bytes for locals (B, C, D pointers)
    mov %rax, 0(%rsp)    # store B
    mov %rcx, 8(%rsp)    # store C
    mov %rdx, 16(%rsp)   # store D

    # Move integer arguments to callee-saved registers
    mov %rdi, %r12       # ni
    mov %rsi, %r13       # nj
    mov %rdx, %r14       # nk
    mov %rcx, %r15       # nl
    mov %r8, %rbx        # tmp
    mov %r9, %rbp        # A

    # Copy alpha and beta and broadcast to ymm2/ymm3
    movsd %xmm0, %xmm2
    movsd %xmm1, %xmm3
    vbroadcastsd %xmm2, %ymm2   # ymm2 = alpha
    vbroadcastsd %xmm3, %ymm3   # ymm3 = beta

    # Load base pointers into registers
    mov 0(%rsp), %r11    # B_ptr
    mov 8(%rsp), %r10    # C_ptr
    mov 16(%rsp), %r9    # D_ptr

    # -----------------------------------------------------------------
    # Part 1: tmp = alpha * (A * B)   (tmp is ni x nj)
    # -----------------------------------------------------------------
    xor %rax, %rax          # i = 0
.Li_loop1:
    cmp %r12, %rax
    jge .Lend_part1

    # rcx = i*nk   (A row offset)
    mov %rax, %rcx
    imul %r14, %rcx
    # rdx = i*nj   (tmp row offset)
    mov %rax, %rdx
    imul %r13, %rdx

    xor %rsi, %rsi          # j = 0
.Lj_loop1:
    cmp %r13, %rsi
    jge .Lnext_i1

    # Check if we have at least 4 consecutive j's
    mov %r13, %rdi
    sub %rsi, %rdi
    cmp $4, %rdi
    jl .Lj_scalar1

    # Vectorized j block (4 doubles)
    vxorpd %ymm4, %ymm4, %ymm4   # acc = 0
    xor %r8, %r8                # k = 0
.Lk_loop1_vec:
    # load a = A[i*nk + k] and broadcast
    mov %rcx, %rdi
    add %r8, %rdi
    vmovsd (%rbp,%rdi,8), %xmm5
    vbroadcastsd %xmm5, %ymm5
    # load b = B[k*nj + j ... j+3]
    mov %r8, %rdi
    imul %r13, %rdi
    add %rsi, %rdi
    vmovupd (%r11,%rdi,8), %ymm6
    # acc += a * b
    vmulpd %ymm5, %ymm6, %ymm7
    vaddpd %ymm7, %ymm4, %ymm4
    inc %r8
    cmp %r14, %r8
    jl .Lk_loop1_vec

    # acc *= alpha
    vmulpd %ymm2, %ymm4, %ymm4
    # store tmp[i*nj + j ... ]
    mov %rdx, %rdi
    add %rsi, %rdi
    vmovupd %ymm4, (%rbx,%rdi,8)

    add $4, %rsi
    jmp .Lj_loop1

.Lj_scalar1:
    # Scalar remainder for j
.Lj_scalar1_loop:
    cmp %r13, %rsi
    jge .Lnext_i1

    vxorpd %xmm4, %xmm4, %xmm4  # sum = 0
    xor %r8, %r8                # k = 0
.Lk_loop1_scalar:
    # a = A[i*nk + k]
    mov %rcx, %rdi
    add %r8, %rdi
    vmovsd (%rbp,%rdi,8), %xmm5
    # b = B[k*nj + j]
    mov %r8, %rdi
    imul %r13, %rdi
    add %rsi, %rdi
    vmovsd (%r11,%rdi,8), %xmm6
    vmulsd %xmm5, %xmm6, %xmm7
    vaddsd %xmm7, %xmm4, %xmm4
    inc %r8
    cmp %r14, %r8
    jl .Lk_loop1_scalar

    # sum *= alpha
    vmulsd %xmm2, %xmm4, %xmm4
    # store tmp[i*nj + j]
    mov %rdx, %rdi
    add %rsi, %rdi
    vmovsd %xmm4, (%rbx,%rdi,8)
    inc %rsi
    jmp .Lj_scalar1_loop

.Lnext_i1:
    inc %rax
    jmp .Li_loop1

.Lend_part1:

    # -----------------------------------------------------------------
    # Part 2: D = beta * D + (alpha*(A*B)) * C
    # Since tmp already contains alpha*(A*B), compute D = beta*D + tmp*C
    # -----------------------------------------------------------------
    xor %rax, %rax          # i = 0
.Li_loop2:
    cmp %r12, %rax
    jge .Lend_part2

    # rcx = i*nl   (D row offset)
    mov %rax, %rcx
    imul %r15, %rcx
    # rdx = i*nj   (tmp row offset)
    mov %rax, %rdx
    imul %r13, %rdx

    xor %rsi, %rsi          # l = 0
.Ll_loop2:
    cmp %r15, %rsi
    jge .Lnext_i2

    # Check for at least 4 consecutive l's
    mov %r15, %rdi
    sub %rsi, %rdi
    cmp $4, %rdi
    jl .Ll_scalar2

    # Vectorized l block
    vxorpd %ymm4, %ymm4, %ymm4   # accumulator = 0
    xor %r8, %r8                # j = 0
.Lj_loop2_vec:
    # load tmp[i*nj + j] and broadcast
    mov %rdx, %rdi
    add %r8, %rdi
    vmovsd (%rbx,%rdi,8), %xmm5
    vbroadcastsd %xmm5, %ymm5
    # load C[j*nl + l ... l+3]
    mov %r8, %rdi
    imul %r15, %rdi
    add %rsi, %rdi
    vmovupd (%r10,%rdi,8), %ymm6
    # acc += tmp * C
    vmulpd %ymm5, %ymm6, %ymm7
    vaddpd %ymm7, %ymm4, %ymm4
    inc %r8
    cmp %r13, %r8
    jl .Lj_loop2_vec

    # D[i*nl + l] = beta * D[i*nl + l] + acc
    mov %rcx, %rdi
    add %rsi, %rdi
    vmovupd (%r9,%rdi,8), %ymm5   # load D
    vmulpd %ymm3, %ymm5, %ymm5    # beta * D
    vaddpd %ymm5, %ymm4, %ymm4    # + acc
    vmovupd %ymm4, (%r9,%rdi,8)   # store back

    add $4, %rsi
    jmp .Ll_loop2

.Ll_scalar2:
    # Scalar remainder for l
.Ll_scalar2_loop:
    cmp %r15, %rsi
    jge .Lnext_i2

    vxorpd %xmm4, %xmm4, %xmm4   # sum = 0
    xor %r8, %r8                # j = 0
.Lj_loop2_scalar:
    # tmp[i*nj + j]
    mov %rdx, %rdi
    add %r8, %rdi
    vmovsd (%rbx,%rdi,8), %xmm5
    # C[j*nl + l]
    mov %r8, %rdi
    imul %r15, %rdi
    add %rsi, %rdi
    vmovsd (%r10,%rdi,8), %xmm6
    vmulsd %xmm5, %xmm6, %xmm7
    vaddsd %xmm7, %xmm4, %xmm4
    inc %r8
    cmp %r13, %r8
    jl .Lj_loop2_scalar

    # D[i*nl + l] = beta * D[i*nl + l] + sum
    mov %rcx, %rdi
    add %rsi, %rdi
    vmovsd (%r9,%rdi,8), %xmm5
    vmulsd %xmm3, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r9,%rdi,8)
    inc %rsi
    jmp .Ll_scalar2_loop

.Lnext_i2:
    inc %rax
    jmp .Li_loop2

.Lend_part2:

    # Epilogue
    add $32, %rsp           # free local space
    pop %rbp
    pop %rbx
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
