.text
.globl trmm
.type trmm, @function

trmm:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # r12 = m, r13 = n, r14 = A, r15 = B
    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %r14
    movq %rcx, %r15

    # Save alpha in xmm15 (scalar)
    movsd %xmm0, %xmm15

    # ---------- Main computation: B = A^T * B ----------
    # for i = 0 .. m-1
    xorq %r8, %r8               # i = 0
.L_for_i:
    cmpq %r12, %r8
    jge .L_after_i

    # k = i+1
    movq %r8, %r9
    incq %r9
    cmpq %r12, %r9
    jge .L_no_k_loop            # no k entries for this i

.L_for_k:
    # Load coefficient A[k*m + i] and broadcast to ymm1
    # Address = A + (k*m + i)*8
    movq %r9, %rbx
    imulq %r12, %rbx            # k*m
    addq %r8, %rbx              # k*m + i
    shlq $3, %rbx
    addq %r14, %rbx
    vbroadcastsd (%rbx), %ymm1  # ymm1 = A[k][i] in all lanes

    # Pointers to rows i and k of B
    # p_i = B + (i*n)*8
    movq %r8, %rax
    imulq %r13, %rax
    shlq $3, %rax
    addq %r15, %rax
    movq %rax, %rbp             # rbp = p_i

    # p_k = B + (k*n)*8
    movq %r9, %rbx
    imulq %r13, %rbx
    shlq $3, %rbx
    addq %r15, %rbx
    movq %rbx, %r11             # r11 = p_k

    # Inner loop over columns j = 0 .. n-1
    xorq %r10, %r10             # j = 0
.L_for_j:
    leaq 4(%r10), %rdx
    cmpq %r13, %rdx
    jg .L_remaining_j

    # Process 4 doubles at a time
    vmovupd (%r11), %ymm0       # B[k][j..j+3]
    vmulpd %ymm1, %ymm0, %ymm0  # A[k][i] * B[k][j]
    vmovupd (%rbp), %ymm2       # B[i][j..j+3]
    vaddpd %ymm0, %ymm2, %ymm2  # B[i][j] += A[k][i]*B[k][j]
    vmovupd %ymm2, (%rbp)

    addq $32, %rbp              # advance 4 doubles
    addq $32, %r11
    addq $4, %r10               # j += 4
    jmp .L_for_j

.L_remaining_j:
    cmpq %r13, %r10
    jge .L_done_j

.L_rem_loop:
    vmovsd (%r11), %xmm0        # B[k][j]
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd (%rbp), %xmm2        # B[i][j]
    vaddsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%rbp)

    addq $8, %rbp
    addq $8, %r11
    incq %r10
    cmpq %r13, %r10
    jl .L_rem_loop

.L_done_j:
    incq %r9                    # k++
    cmpq %r12, %r9
    jl .L_for_k

.L_no_k_loop:
    incq %r8                    # i++
    jmp .L_for_i

.L_after_i:
    # ---------- Scale by alpha ----------
    vbroadcastsd %xmm15, %ymm15 # broadcast alpha to ymm15

    xorq %r8, %r8               # i = 0
.L_scalar_i:
    cmpq %r12, %r8
    jge .L_scalar_done

    # row pointer = B + (i*n)*8
    movq %r8, %rax
    imulq %r13, %rax
    shlq $3, %rax
    addq %r15, %rax

    xorq %r10, %r10             # j = 0
.L_scalar_j:
    leaq 4(%r10), %rdx
    cmpq %r13, %rdx
    jg .L_scalar_rem

    vmovupd (%rax), %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq $32, %rax
    addq $4, %r10
    jmp .L_scalar_j

.L_scalar_rem:
    cmpq %r13, %r10
    jge .L_scalar_next_i
.L_scalar_rem_loop:
    vmovsd (%rax), %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%rax)
    addq $8, %rax
    incq %r10
    cmpq %r13, %r10
    jl .L_scalar_rem_loop

.L_scalar_next_i:
    incq %r8
    jmp .L_scalar_i

.L_scalar_done:
    # Restore callee-saved registers
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size trmm, .-trmm
