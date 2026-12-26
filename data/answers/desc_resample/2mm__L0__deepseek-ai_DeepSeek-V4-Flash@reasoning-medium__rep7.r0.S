.text
.globl mm2
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A,
#          const double *B, const double *C, double *D)
mm2:
    # Save callee-saved registers and allocate local space
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $32, %rsp

    # Save original nl, xmm6, xmm7
    movq %rcx, (%rsp)          # nl
    movsd %xmm6, 8(%rsp)
    movsd %xmm7, 16(%rsp)

    # Set alpha and beta to callee-saved XMM registers
    movsd %xmm0, %xmm6         # alpha
    movsd %xmm1, %xmm7         # beta

    # Move integer arguments to callee-saved registers
    movq %rdi, %r12            # ni
    movq %rsi, %r13            # nj
    movq %rdx, %r14            # nk

    # Load pointers
    movq %r8, %rbx             # tmp
    movq %r9, %rbp             # A
    movq 88(%rsp), %r10        # B
    movq 96(%rsp), %r11        # C
    movq 104(%rsp), %r15       # D

    # ------------------- Part 1: compute tmp -------------------
    movq $0, %r9               # i = 0
outer_i1:
    cmpq %r12, %r9
    jge end_outer_i1

    # tmp_row = tmp + i*nj
    movq %r9, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%rbx,%rax), %rdx     # rdx = tmp_row

    # A_row = A + i*nk
    movq %r9, %rax
    imulq %r14, %rax
    shlq $3, %rax
    leaq (%rbp,%rax), %rsi     # rsi = A_row

    # Zero tmp_row
    movq $0, %rcx              # j = 0
zero_loop1:
    cmpq %r13, %rcx
    jge zero_done1
    leaq 4(%rcx), %rax
    cmpq %r13, %rax
    jg zero_scalar1
    vpxor %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rcx,8)
    addq $4, %rcx
    jmp zero_loop1
zero_scalar1:
    vxorpd %xmm0, %xmm0, %xmm0
    movsd %xmm0, (%rdx,%rcx,8)
    incq %rcx
    jmp zero_loop1
zero_done1:

    # k loop
    movq $0, %r8               # k = 0
k_loop1:
    cmpq %r14, %r8
    jge k_done1

    # a = alpha * A_row[k]
    movsd (%rsi,%r8,8), %xmm2
    mulsd %xmm6, %xmm2
    vbroadcastsd %xmm2, %ymm3

    # B_row = B + k*nj
    movq %r8, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%r10,%rax), %rax     # rax = B_row

    # inner j loop
    movq $0, %rcx              # j = 0
j_loop1:
    cmpq %r13, %rcx
    jge j_done1
    leaq 4(%rcx), %rdi
    cmpq %r13, %rdi
    jg j_scalar1

    vmovupd (%rdx,%rcx,8), %ymm4
    vmovupd (%rax,%rcx,8), %ymm5
    vmulpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm4, %ymm5, %ymm4
    vmovupd %ymm4, (%rdx,%rcx,8)
    addq $4, %rcx
    jmp j_loop1

j_scalar1:
    movsd (%rdx,%rcx,8), %xmm4
    movsd (%rax,%rcx,8), %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%rdx,%rcx,8)
    incq %rcx
    jmp j_loop1
j_done1:

    incq %r8
    jmp k_loop1
k_done1:

    incq %r9
    jmp outer_i1
end_outer_i1:

    # ------------------- Part 2: update D -------------------
    # Load nl into rbp, free A pointer
    movq (%rsp), %rbp          # rbp = nl

    movq $0, %r9               # i = 0
outer_i2:
    cmpq %r12, %r9
    jge end_outer_i2

    # D_row = D + i*nl
    movq %r9, %rax
    imulq %rbp, %rax
    shlq $3, %rax
    leaq (%r15,%rax), %rdx     # rdx = D_row

    # tmp_row = tmp + i*nj
    movq %r9, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%rbx,%rax), %rsi     # rsi = tmp_row

    # nl8 = nl * 8 (for C row strides)
    movq %rbp, %rdi
    shlq $3, %rdi

    # j loop
    movq $0, %rcx              # j = 0
j_loop2:
    cmpq %rbp, %rcx
    jge j_done2

    leaq 4(%rcx), %rax
    cmpq %rbp, %rax
    jg j_scalar2

    # vector: acc = beta * D[j]
    vmovupd (%rdx,%rcx,8), %ymm4
    vmulpd %ymm7, %ymm4, %ymm4

    # k loop
    movq $0, %r8               # k = 0
    movq %r11, %rax            # C_row = C (k=0)
k_loop2:
    cmpq %r13, %r8
    jge k_done2

    movsd (%rsi,%r8,8), %xmm2   # tmp[i][k]
    vbroadcastsd %xmm2, %ymm5
    vmovupd (%rax,%rcx,8), %ymm6  # C[k][j..j+3]
    vfmadd231pd %ymm5, %ymm6, %ymm4
    addq %rdi, %rax            # C_row += nl*8
    incq %r8
    jmp k_loop2

k_done2:
    vmovupd %ymm4, (%rdx,%rcx,8)
    addq $4, %rcx
    jmp j_loop2

j_scalar2:
    # scalar: acc = beta*D[j] + sum_k tmp[i][k]*C[k][j]
    movsd (%rdx,%rcx,8), %xmm0
    mulsd %xmm7, %xmm0

    movq $0, %r8               # k = 0
k_scalar2_loop:
    cmpq %r13, %r8
    jge k_scalar2_done

    movsd (%rsi,%r8,8), %xmm2   # tmp[i][k]
    # C[k][j] = C + k*nl + j
    movq %r8, %rax
    imulq %rbp, %rax
    shlq $3, %rax
    addq %r11, %rax
    movsd (%rax,%rcx,8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    incq %r8
    jmp k_scalar2_loop

k_scalar2_done:
    movsd %xmm0, (%rdx,%rcx,8)
    incq %rcx
    jmp j_loop2

j_done2:
    incq %r9
    jmp outer_i2
end_outer_i2:

    # Restore callee-saved registers
    vzeroupper
    movsd 8(%rsp), %xmm6
    movsd 16(%rsp), %xmm7
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
