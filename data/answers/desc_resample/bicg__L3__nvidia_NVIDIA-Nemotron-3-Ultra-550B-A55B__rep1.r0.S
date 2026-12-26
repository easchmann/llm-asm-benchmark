.section .text
.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) before pushing registers
    mov 8(%rsp), %r10          # r

    # Prologue: save callee-saved registers
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Register assignment:
    # rbx = m, r12 = n, r13 = A, r14 = s, r15 = q
    # r9 = p, r10 = r
    mov %rdi, %rbx             # m
    mov %rsi, %r12             # n
    mov %rdx, %r13             # A
    mov %rcx, %r14             # s
    mov %r8, %r15              # q
    # r9 = p (already)
    # r10 = r (already)

    # ------------------------------------------------------------
    # Zero s array (m elements) using vectorized stores
    # ------------------------------------------------------------
    mov %rbx, %rdx
    and $~3, %rdx              # vector_limit = m & ~3
    vxorpd %ymm0, %ymm0, %ymm0 # zero vector
    xor %rcx, %rcx             # j = 0
zero_vec_loop:
    cmp %rdx, %rcx
    jge zero_vec_done
    vmovupd %ymm0, (%r14, %rcx, 8)
    add $4, %rcx
    jmp zero_vec_loop
zero_vec_done:
    cmp %rbx, %rcx
    jge zero_done
zero_scalar_loop:
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r14, %rcx, 8)
    inc %rcx
    cmp %rbx, %rcx
    jl zero_scalar_loop
zero_done:

    # ------------------------------------------------------------
    # Compute q = A * p   (q has n elements)
    # ------------------------------------------------------------
    xor %r11, %r11             # i = 0
q_outer_loop:
    cmp %r12, %r11
    jge q_outer_done

    # row_ptr = A + i * m * 8
    mov %r11, %rax
    imul %rbx, %rax            # i * m
    shl $3, %rax               # *8
    add %r13, %rax             # row_ptr in rax

    vxorpd %ymm0, %ymm0, %ymm0 # accumulator for dot product

    # Vectorized inner loop (4 doubles per iteration)
    mov %rbx, %rdx
    and $~3, %rdx              # vector_limit
    xor %rcx, %rcx             # j = 0
q_vec_loop:
    cmp %rdx, %rcx
    jge q_vec_done
    vmovupd (%r9, %rcx, 8), %ymm1     # load p[j:j+4]
    vmovupd (%rax, %rcx, 8), %ymm2    # load A[row+j:row+j+4]
    vmulpd %ymm1, %ymm2, %ymm1        # multiply
    vaddpd %ymm1, %ymm0, %ymm0        # accumulate
    add $4, %rcx
    jmp q_vec_loop
q_vec_done:

    # Scalar remainder loop
    cmp %rbx, %rcx
    jge q_remainder_done
q_scalar_loop:
    vmovsd (%r9, %rcx, 8), %xmm1
    vmovsd (%rax, %rcx, 8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0        # add to low element of ymm0
    inc %rcx
    cmp %rbx, %rcx
    jl q_scalar_loop
q_remainder_done:

    # Horizontal sum of ymm0 -> scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # Store result to q[i]
    vmovsd %xmm0, (%r15, %r11, 8)

    inc %r11
    jmp q_outer_loop
q_outer_done:

    # ------------------------------------------------------------
    # Compute s = A^T * r   (s has m elements, already zeroed)
    # ------------------------------------------------------------
    xor %r11, %r11             # i = 0
s_outer_loop:
    cmp %r12, %r11
    jge s_outer_done

    # Load r[i] and broadcast to ymm3
    vmovsd (%r10, %r11, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # row_ptr = A + i * m * 8
    mov %r11, %rax
    imul %rbx, %rax
    shl $3, %rax
    add %r13, %rax

    # Vectorized inner loop over columns (j)
    mov %rbx, %rdx
    and $~3, %rdx              # vector_limit
    xor %rcx, %rcx             # j = 0
s_vec_loop:
    cmp %rdx, %rcx
    jge s_vec_done
    vmovupd (%r14, %rcx, 8), %ymm4   # load s[j:j+4]
    vmovupd (%rax, %rcx, 8), %ymm5   # load A[row+j:row+j+4]
    vmulpd %ymm3, %ymm5, %ymm5       # multiply by r[i]
    vaddpd %ymm5, %ymm4, %ymm4       # accumulate
    vmovupd %ymm4, (%r14, %rcx, 8)   # store back to s
    add $4, %rcx
    jmp s_vec_loop
s_vec_done:

    # Scalar remainder loop
    cmp %rbx, %rcx
    jge s_remainder_done
s_scalar_loop:
    vmovsd (%r14, %rcx, 8), %xmm4
    vmovsd (%rax, %rcx, 8), %xmm5
    vmulsd %xmm3, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r14, %rcx, 8)
    inc %rcx
    cmp %rbx, %rcx
    jl s_scalar_loop
s_remainder_done:

    inc %r11
    jmp s_outer_loop
s_outer_done:

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size bicg, .-bicg
