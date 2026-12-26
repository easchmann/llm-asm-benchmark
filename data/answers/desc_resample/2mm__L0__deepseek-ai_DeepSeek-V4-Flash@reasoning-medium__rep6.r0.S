.text
.globl mm2
.type mm2, @function

mm2:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp

    # Save arguments to stable locations / callee-saved regs
    mov %rdi, %r12          # ni
    mov %rsi, %r13          # nj
    mov %rdx, %r14          # nk
    mov %rcx, %r15          # nl
    mov %r8, %rbx           # tmp
    mov %r9, %r10           # A (temporarily)

    # Load stack arguments
    mov 16(%rbp), %r11      # B
    mov 24(%rbp), %rsi      # C
    mov 32(%rbp), %rdi      # D

    # Store bases and alpha/beta in locals
    mov %r10, -32(%rbp)     # A
    mov %r11, -8(%rbp)      # B
    mov %rsi, -16(%rbp)     # C
    mov %rdi, -24(%rbp)     # D
    movsd %xmm0, -40(%rbp)  # alpha
    movsd %xmm1, -48(%rbp)  # beta

    # --------------------------------------------------------------
    # First loop: tmp = alpha * A * B
    # --------------------------------------------------------------
    xor %r8d, %r8d          # i = 0
.L1_i:
    cmp %r12, %r8
    jge .L1_end_i

    # A_row = A + i*nk
    mov %r8, %rax
    imul %r14, %rax
    mov -32(%rbp), %r10
    lea (%r10,%rax,8), %r9  # A_row

    # tmp_row = tmp + i*nj
    mov %r8, %rax
    imul %r13, %rax
    lea (%rbx,%rax,8), %rdx # tmp_row

    xor %ecx, %ecx          # j = 0
    mov %r13, %rax
    sub $3, %rax
    jle .L1_scalar

.L1_vec_j:
    vxorpd %ymm0, %ymm0, %ymm0
    xor %r11d, %r11d        # k = 0
.L1_k:
    vbroadcastsd (%r9,%r11,8), %ymm1   # A[i][k]
    mov -8(%rbp), %rax
    mov %r11, %r10
    imul %r13, %r10         # k*nj
    lea (%rax,%r10,8), %r10 # B_row
    vmovupd (%r10,%rcx,8), %ymm2       # B[k][j..j+3]
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    inc %r11
    cmp %r14, %r11
    jl .L1_k

    # Scale by alpha and store
    vmovsd -40(%rbp), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rcx,8)

    add $4, %rcx
    mov %r13, %rax
    sub %rcx, %rax
    cmp $4, %rax
    jge .L1_vec_j

.L1_scalar:
    cmp %rcx, %r13
    jle .L1_end_j
.L1_s_j:
    vxorpd %xmm0, %xmm0, %xmm0
    xor %r11d, %r11d
.L1_s_k:
    vmovsd (%r9,%r11,8), %xmm1
    mov -8(%rbp), %rax
    mov %r11, %r10
    imul %r13, %r10
    lea (%rax,%r10,8), %r10
    vmovsd (%r10,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0
    inc %r11
    cmp %r14, %r11
    jl .L1_s_k
    vmulsd -40(%rbp), %xmm0, %xmm0
    vmovsd %xmm0, (%rdx,%rcx,8)
    inc %rcx
    jmp .L1_s_j

.L1_end_j:
    inc %r8
    jmp .L1_i
.L1_end_i:

    # --------------------------------------------------------------
    # Second loop: D = beta*D + tmp*C
    # --------------------------------------------------------------
    xor %r8d, %r8d          # i = 0
.L2_i:
    cmp %r12, %r8
    jge .L2_end_i

    # D_row = D + i*nl
    mov %r8, %rax
    imul %r15, %rax
    mov -24(%rbp), %rsi
    lea (%rsi,%rax,8), %rdx # D_row

    # tmp_row = tmp + i*nj
    mov %r8, %rax
    imul %r13, %rax
    lea (%rbx,%rax,8), %r9  # tmp_row

    xor %ecx, %ecx          # j = 0
    mov %r15, %rax
    sub $3, %rax
    jle .L2_scalar

.L2_vec_j:
    # Start with beta * D
    vmovupd (%rdx,%rcx,8), %ymm0
    vmovsd -48(%rbp), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmulpd %ymm1, %ymm0, %ymm0

    xor %r10d, %r10d        # k = 0
.L2_k:
    vmovsd (%r9,%r10,8), %xmm2       # tmp[i][k]
    vbroadcastsd %xmm2, %ymm2
    mov -16(%rbp), %rax
    mov %r10, %r11
    imul %r15, %r11         # k*nl
    lea (%rax,%r11,8), %r11 # C_row
    vmovupd (%r11,%rcx,8), %ymm3     # C[k][j..j+3]
    vmulpd %ymm2, %ymm3, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    inc %r10
    cmp %r13, %r10
    jl .L2_k

    vmovupd %ymm0, (%rdx,%rcx,8)
    add $4, %rcx
    mov %r15, %rax
    sub %rcx, %rax
    cmp $4, %rax
    jge .L2_vec_j

.L2_scalar:
    cmp %rcx, %r15
    jle .L2_end_j
.L2_s_j:
    vmovsd -48(%rbp), %xmm1
    vmovsd (%rdx,%rcx,8), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0

    xor %r10d, %r10d
.L2_s_k:
    vmovsd (%r9,%r10,8), %xmm2
    mov -16(%rbp), %rax
    mov %r10, %r11
    imul %r15, %r11
    lea (%rax,%r11,8), %r11
    vmovsd (%r11,%rcx,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0
    inc %r10
    cmp %r13, %r10
    jl .L2_s_k

    vmovsd %xmm0, (%rdx,%rcx,8)
    inc %rcx
    jmp .L2_s_j

.L2_end_j:
    inc %r8
    jmp .L2_i
.L2_end_i:

    # Epilogue
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size mm2, .-mm2
