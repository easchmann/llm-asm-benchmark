.text
.globl gemver
.type gemver, @function
gemver:
    # ============================================================
    # Prologue: save callee-saved registers, spill alpha/beta,
    #           load all arguments into registers.
    # ============================================================
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp                  # space for alpha, beta

    vmovsd %xmm0, (%rsp)           # spill alpha
    vmovsd %xmm1, 8(%rsp)          # spill beta

    mov %rdi, %rbx                 # n
    mov %rsi, %r12                 # A
    mov %rdx, %r13                 # u1
    mov %rcx, %r14                 # v1
    mov %r8,  %r15                 # u2
    mov %r9,  %rbp                 # v2

    # Stack arguments (w, x, y, z) at fixed offsets from RSP after prologue:
    # 6 pushes = 48 bytes, +16 = 64. Original stack args at RSP+64+8, +16, +24, +32.
    mov 72(%rsp), %r10             # w
    mov 80(%rsp), %r11             # x
    mov 88(%rsp), %r8              # y
    mov 96(%rsp), %r9              # z

    mov %rbx, %rax
    shl $3, %rax                   # rax = n*8 (row stride in bytes)

    # ============================================================
    # Phase 1: A += u1*v1^T + u2*v2^T
    # ============================================================
    mov %rbx, %r10                 # outer loop counter i = n
    mov %r12, %rsi                 # row_ptr = A
.L1_outer:
    test %r10, %r10
    jz .L1_done

    # Broadcast u1[i] and u2[i]
    vmovsd (%r13), %xmm0           # u1[i]
    vmovsd (%r15), %xmm2           # u2[i]
    vbroadcastsd %xmm0, %ymm0      # ymm0 = u1[i]
    vbroadcastsd %xmm2, %ymm2      # ymm2 = u2[i]

    mov %rbx, %rcx                 # inner counter j = n
    mov %r14, %rdi                 # v1_ptr
    mov %rbp, %rdx                 # v2_ptr
    mov %rsi, %r9                  # a_ptr = row_ptr
.L1_vec:
    cmp $4, %rcx
    jl .L1_scalar

    vmovupd (%rdi), %ymm3          # v1[j:j+4]
    vmovupd (%rdx), %ymm4          # v2[j:j+4]
    vmovupd (%r9), %ymm5           # A[i,j:j+4]

    vmulpd %ymm3, %ymm0, %ymm6     # u1[i]*v1
    vmulpd %ymm4, %ymm2, %ymm7     # u2[i]*v2
    vaddpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm7, %ymm5, %ymm5

    vmovupd %ymm5, (%r9)           # store back

    add $32, %rdi
    add $32, %rdx
    add $32, %r9
    sub $4, %rcx
    jmp .L1_vec

.L1_scalar:
    test %rcx, %rcx
    jz .L1_next_row

    vmovsd (%rdi), %xmm3
    vmovsd (%rdx), %xmm4
    vmovsd (%r9), %xmm5

    vmulsd %xmm3, %xmm0, %xmm6
    vmulsd %xmm4, %xmm2, %xmm7
    vaddsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm7, %xmm5, %xmm5

    vmovsd %xmm5, (%r9)

    add $8, %rdi
    add $8, %rdx
    add $8, %r9
    dec %rcx
    jnz .L1_scalar

.L1_next_row:
    add %rax, %rsi                 # next row
    add $8, %r13                   # u1++
    add $8, %r15                   # u2++
    dec %r10
    jnz .L1_outer

.L1_done:

    # ============================================================
    # Phase 2a: x += z
    # ============================================================
    # Reload z base (clobbered in Phase 1)
    mov 96(%rsp), %rsi             # z
    mov %rbx, %rcx                 # counter = n
    mov %r11, %rdi                 # x
.L2a_vec:
    cmp $4, %rcx
    jl .L2a_scalar

    vmovupd (%rdi), %ymm0
    vmovupd (%rsi), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)

    add $32, %rdi
    add $32, %rsi
    sub $4, %rcx
    jmp .L2a_vec

.L2a_scalar:
    test %rcx, %rcx
    jz .L2a_done

    vmovsd (%rdi), %xmm0
    vmovsd (%rsi), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi)

    add $8, %rdi
    add $8, %rsi
    dec %rcx
    jnz .L2a_scalar

.L2a_done:

    # ============================================================
    # Phase 2b: x += beta * A^T * y
    # ============================================================
    vmovsd 8(%rsp), %xmm1          # beta
    mov %rbx, %r10                 # j counter = n
    mov %r12, %rsi                 # row_ptr = A
.L2b_outer:
    test %r10, %r10
    jz .L2b_done

    vmovsd (%r8), %xmm0            # y[j]
    vmulsd %xmm1, %xmm0, %xmm0     # beta * y[j]
    vbroadcastsd %xmm0, %ymm0      # broadcast factor

    mov %rbx, %rcx                 # i counter = n
    mov %rsi, %rdi                 # a_ptr = row_ptr (A[j,i])
    mov %r11, %rdx                 # x_ptr
.L2b_vec:
    cmp $4, %rcx
    jl .L2b_scalar

    vmovupd (%rdx), %ymm1          # x[i:i+4]
    vmovupd (%rdi), %ymm2          # A[j,i:i+4]
    vfmadd231pd %ymm0, %ymm2, %ymm1  # x = factor * A + x
    vmovupd %ymm1, (%rdx)

    add $32, %rdi
    add $32, %rdx
    sub $4, %rcx
    jmp .L2b_vec

.L2b_scalar:
    test %rcx, %rcx
    jz .L2b_next_row

    vmovsd (%rdx), %xmm1
    vmovsd (%rdi), %xmm2
    vfmadd231sd %xmm0, %xmm2, %xmm1
    vmovsd %xmm1, (%rdx)

    add $8, %rdi
    add $8, %rdx
    dec %rcx
    jnz .L2b_scalar

.L2b_next_row:
    add %rax, %rsi                 # next row
    add $8, %r8                    # y++
    dec %r10
    jnz .L2b_outer

.L2b_done:

    # ============================================================
    # Phase 3: w = w + alpha * A * x
    # ============================================================
    # Reload w base (clobbered in Phase 1/2b) and alpha
    mov 72(%rsp), %rdi             # w
    vmovsd (%rsp), %xmm1           # alpha (keep in xmm1 for scalar mul)

    mov %rbx, %rdx                 # i counter = n
    mov %r12, %rsi                 # row_ptr = A
.L3_outer:
    test %rdx, %rdx
    jz .L3_done

    vxorpd %ymm2, %ymm2, %ymm2     # vector accumulator = 0

    mov %rbx, %rcx                 # j counter = n
    mov %rsi, %r8                  # a_ptr
    mov %r11, %r9                  # x_ptr
.L3_vec:
    cmp $4, %rcx
    jl .L3_scalar

    vmovupd (%r8), %ymm0           # A[i,j:j+4]
    vmovupd (%r9), %ymm1           # x[j:j+4]
    vfmadd231pd %ymm1, %ymm0, %ymm2  # acc += A * x

    add $32, %r8
    add $32, %r9
    sub $4, %rcx
    jmp .L3_vec

.L3_scalar:
    # Horizontal sum of vector accumulator -> xmm2 (scalar)
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2    # total sum in xmm2[63:0]

    test %rcx, %rcx
    jz .L3_scale_add

    # Scalar remainder: accumulate directly into xmm2 (low 64 bits)
.L3_scalar_loop:
    vmovsd (%r8), %xmm0            # A[i,j]
    vmovsd (%r9), %xmm3            # x[j]
    vfmadd231sd %xmm3, %xmm0, %xmm2  # xmm2 += A*x
    add $8, %r8
    add $8, %r9
    dec %rcx
    jnz .L3_scalar_loop

.L3_scale_add:
    # xmm2 holds dot product
    vmulsd %xmm1, %xmm2, %xmm0     # alpha * dot
    vmovsd (%rdi), %xmm3           # w[i]
    vaddsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%rdi)           # store

    add %rax, %rsi                 # next row
    add $8, %rdi                   # w++
    dec %rdx
    jnz .L3_outer

.L3_done:

    # ============================================================
    # Epilogue
    # ============================================================
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    vzeroupper
    ret

.size gemver, .-gemver
