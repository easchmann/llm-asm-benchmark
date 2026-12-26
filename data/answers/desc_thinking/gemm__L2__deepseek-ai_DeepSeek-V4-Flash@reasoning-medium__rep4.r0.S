    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B

gemm:
    # Preserve callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Move parameters to callee-saved registers
    mov %rdi, %r12      # ni
    mov %rsi, %r13      # nj
    mov %rdx, %r14      # nk
    mov %rcx, %r15      # C
    mov %r8,  %rbx      # A
    mov %r9,  %rbp      # B

    # Compute B_stride = nj * 8 (bytes between B rows)
    mov %r13, %rax
    shl $3, %rax
    mov %rax, %rdi      # rdi = B_stride

    # If ni == 0, exit
    test %r12, %r12
    jz  .Lend

    # i = 0
    xor %r8d, %r8d

.Louter_i:
    # a_row = A + i * nk
    mov %r8, %rax
    imul %r14, %rax
    shl $3, %rax
    add %rbx, %rax
    mov %rax, %r11      # a_row

    # c_row = C + i * nj
    mov %r8, %rax
    imul %r13, %rax
    shl $3, %rax
    add %r15, %rax
    mov %rax, %r10      # c_row

    # j = 0
    xor %r9d, %r9d

    # If nj < 4, only scalar remainder
    cmp $4, %r13
    jl .Lscalar_j

.Lloop_j4:
    # c_ptr = c_row + j * 8
    mov %r9, %rax
    shl $3, %rax
    add %r10, %rax
    # load C[i][j..j+3], multiply by beta
    vmovupd (%rax), %ymm2
    vbroadcastsd %xmm1, %ymm3
    vmulpd %ymm2, %ymm3, %ymm0   # acc = beta * C

    # b_ptr = B + j * 8
    mov %r9, %rdx
    shl $3, %rdx
    add %rbp, %rdx

    # a_ptr = a_row
    mov %r11, %rsi
    xor %ecx, %ecx      # k = 0

.Lloop_k4:
    # a_scaled = alpha * a_row[k]
    vmovsd (%rsi), %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    vbroadcastsd %xmm4, %ymm4
    # load B[k][j..j+3]
    vmovupd (%rdx), %ymm5
    # acc += a_scaled * B
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0

    add $8, %rsi        # next A element
    add %rdi, %rdx      # next B row (same j)
    inc %rcx
    cmp %r14, %rcx
    jne .Lloop_k4

    # store acc to C
    vmovupd %ymm0, (%rax)

    # j += 4
    add $4, %r9
    # if j <= (nj-4) continue the vector loop
    mov %r13, %rax
    sub $4, %rax
    cmp %rax, %r9
    jle .Lloop_j4

.Lscalar_j:
    # remainder j's, handled one by one
    cmp %r13, %r9
    jge .Lnext_i

.Lloop_j_scalar:
    # c_ptr = c_row + j * 8
    mov %r9, %rax
    shl $3, %rax
    add %r10, %rax

    # acc_scalar = beta * C[i][j]
    vmovsd (%rax), %xmm2
    vmulsd %xmm1, %xmm2, %xmm3

    # b_ptr = B + j * 8
    mov %r9, %rdx
    shl $3, %rdx
    add %rbp, %rdx

    # a_ptr = a_row
    mov %r11, %rsi
    xor %ecx, %ecx      # k = 0

.Lloop_k_scalar:
    # a_scaled = alpha * a_row[k]
    vmovsd (%rsi), %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    # b = B[k][j]
    vmovsd (%rdx), %xmm5
    # acc += a_scaled * b
    vmulsd %xmm4, %xmm5, %xmm6
    vaddsd %xmm6, %xmm3, %xmm3

    add $8, %rsi
    add %rdi, %rdx
    inc %rcx
    cmp %r14, %rcx
    jne .Lloop_k_scalar

    # store scalar result
    vmovsd %xmm3, (%rax)

    inc %r9
    cmp %r13, %r9
    jl .Lloop_j_scalar

.Lnext_i:
    inc %r8             # i++
    cmp %r12, %r8
    jl .Louter_i

.Lend:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
