.globl mm2
.text

mm2:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Copy dimensions
    movq %rdi, %r12            # ni
    movq %rsi, %r13            # nj
    movq %rdx, %r14            # nk
    movq %rcx, %r15            # nl

    # After pushing 6 registers, stack offsets shift by 48 bytes
    # Stack args: B at 8(%rsp) originally → 56(%rsp) now
    #             C at 16(%rsp) → 64(%rsp) now
    #             D at 24(%rsp) → 72(%rsp) now
    movq %r9, %rbx             # A
    movq 56(%rsp), %rbp        # B
    movq 64(%rsp), %r9         # C
    movq 72(%rsp), %r10        # D

    # Broadcast alpha and beta (use movsd for xmm to memory)
    subq $16, %rsp
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)
    vbroadcastsd 0(%rsp), %ymm2   # alpha
    vbroadcastsd 8(%rsp), %ymm3   # beta
    addq $16, %rsp

    # ==================== Phase 1: tmp = alpha * (A*B) =========================
    xorq %r11, %r11            # i = 0
.L_i_loop_1:
    cmpq %r12, %r11
    jge .L_end_i_1

    # tmp row start = tmp + i*nj*8
    movq %r11, %rax
    imulq %r13, %rax
    leaq (%r8,%rax,8), %rcx    # rcx = &tmp[i][0]

    # A row start = A + i*nk*8
    movq %r11, %rax
    imulq %r14, %rax
    leaq (%rbx,%rax,8), %rdx   # rdx = &A[i][0]

    xorq %rsi, %rsi            # j = 0
.L_j_loop_1:
    # Check if we have at least 4 columns left
    movq %r13, %rax
    subq %rsi, %rax
    cmpq $4, %rax
    jl .L_tail_1

    vxorpd %ymm4, %ymm4, %ymm4   # zero accumulator

    xorq %rdi, %rdi            # k = 0
.L_k_loop_1:
    cmpq %r14, %rdi
    jge .L_end_k_1

    # A[i][k] -> broadcast
    vmovsd (%rdx,%rdi,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # B[k][j..j+3]
    movq %rdi, %rax
    imulq %r13, %rax
    leaq (%rbp,%rax,8), %r9
    vmovupd (%r9,%rsi,8), %ymm5

    vfmadd231pd %ymm0, %ymm5, %ymm4

    incq %rdi
    jmp .L_k_loop_1
.L_end_k_1:

    # multiply by alpha
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rsi,8)

    addq $4, %rsi
    jmp .L_j_loop_1

    # Scalar tail for j (0..3 remaining)
.L_tail_1:
.L_tail_loop_1:
    cmpq %r13, %rsi
    jge .L_end_tail_1

    vxorpd %xmm4, %xmm4, %xmm4

    xorq %rdi, %rdi
.L_tail_k_1:
    cmpq %r14, %rdi
    jge .L_end_tail_k_1

    vmovsd (%rdx,%rdi,8), %xmm0
    movq %rdi, %rax
    imulq %r13, %rax
    leaq (%rbp,%rax,8), %r9
    vmovsd (%r9,%rsi,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm0
    vaddsd %xmm0, %xmm4, %xmm4

    incq %rdi
    jmp .L_tail_k_1
.L_end_tail_k_1:

    # multiply by alpha (use only lower 64 bits)
    vmovsd %xmm2, %xmm4, %xmm4   # This is valid: copy lower 64 bits from xmm2 to low 64 of xmm4
    # Actually we want to multiply, not copy. Let's do proper multiply:
    vmovsd %xmm2, %xmm2, %xmm2   # not needed
    # Correct approach: multiply scalar with alpha
    # Use xmm0 as temporary
    vmovddup %xmm2, %xmm0        # broadcast alpha to both lanes (but only low lane matters)
    vmulsd %xmm0, %xmm4, %xmm4   # multiply low lanes
    vmovsd %xmm4, (%rcx,%rsi,8)

    incq %rsi
    jmp .L_tail_loop_1
.L_end_tail_1:

    incq %r11
    jmp .L_i_loop_1
.L_end_i_1:

    # ==================== Phase 2: D = beta*D + tmp*C =========================
    xorq %r11, %r11            # i = 0
.L_i_loop_2:
    cmpq %r12, %r11
    jge .L_end_i_2

    # tmp row start
    movq %r11, %rax
    imulq %r13, %rax
    leaq (%r8,%rax,8), %rdx    # rdx = &tmp[i][0]

    # D row start
    movq %r11, %rax
    imulq %r15, %rax
    leaq (%r10,%rax,8), %rcx   # rcx = &D[i][0]

    xorq %rsi, %rsi            # j = 0
.L_j_loop_2:
    # Check if nl-j >= 4
    movq %r15, %rax
    subq %rsi, %rax
    cmpq $4, %rax
    jl .L_tail_2

    vxorpd %ymm4, %ymm4, %ymm4

    xorq %rdi, %rdi            # k = 0
.L_k_loop_2:
    cmpq %r13, %rdi
    jge .L_end_k_2

    # tmp[i][k] -> broadcast
    vmovsd (%rdx,%rdi,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # C[k][j..j+3]
    movq %rdi, %rax
    imulq %r15, %rax
    leaq (%r9,%rax,8), %rax
    vmovupd (%rax,%rsi,8), %ymm5

    vfmadd231pd %ymm0, %ymm5, %ymm4

    incq %rdi
    jmp .L_k_loop_2
.L_end_k_2:

    # load D[i][j..j+3]
    vmovupd (%rcx,%rsi,8), %ymm5
    vmulpd %ymm3, %ymm5, %ymm5   # beta * D
    vaddpd %ymm4, %ymm5, %ymm4

    vmovupd %ymm4, (%rcx,%rsi,8)

    addq $4, %rsi
    jmp .L_j_loop_2

    # Scalar tail for nl%4
.L_tail_2:
.L_tail_loop_2:
    cmpq %r15, %rsi
    jge .L_end_tail_2

    vxorpd %xmm4, %xmm4, %xmm4

    xorq %rdi, %rdi
.L_tail_k_2:
    cmpq %r13, %rdi
    jge .L_end_tail_k_2

    vmovsd (%rdx,%rdi,8), %xmm0
    movq %rdi, %rax
    imulq %r15, %rax
    leaq (%r9,%rax,8), %rax
    vmovsd (%rax,%rsi,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm0
    vaddsd %xmm0, %xmm4, %xmm4

    incq %rdi
    jmp .L_tail_k_2
.L_end_tail_k_2:

    vmovsd (%rcx,%rsi,8), %xmm0
    vmulpd %xmm3, %xmm0, %xmm0   # use vmulpd for scalar
    vaddsd %xmm0, %xmm4, %xmm4
    vmovsd %xmm4, (%rcx,%rsi,8)

    incq %rsi
    jmp .L_tail_loop_2
.L_end_tail_2:

    incq %r11
    jmp .L_i_loop_2
.L_end_i_2:

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .note.GNU-stack,"",@progbits
