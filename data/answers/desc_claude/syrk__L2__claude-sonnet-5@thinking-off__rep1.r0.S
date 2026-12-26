# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# rdi = n
# rsi = m
# xmm0 = alpha
# xmm1 = beta
# rdx = C
# rcx = A
#
# C = alpha * A * A^T + beta * C  on lower triangle (j <= i) of C only.

.globl syrk
.text
.p2align 4
syrk:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    # Save args
    mov %rdi, %r8        # n
    mov %rsi, %r9        # m
    mov %rdx, %r10        # C
    mov %rcx, %r11        # A

    # broadcast alpha, beta into xmm regs we keep around
    movsd %xmm0, %xmm2    # alpha in xmm2
    movsd %xmm1, %xmm3    # beta in xmm3

    test %r8, %r8
    jle .Ldone
    test %r9, %r9
    jle .Ldone

    # row stride for A in bytes = m*8
    mov %r9, %r12
    shl $3, %r12          # r12 = m*8 (A row stride bytes)

    # row stride for C in bytes = n*8
    mov %r8, %r13
    shl $3, %r13          # r13 = n*8 (C row stride bytes)

    xor %rbp, %rbp         # i = 0  (loop over rows i)

.Lrow_loop:
    cmp %r8, %rbp
    jge .Ldone

    # A_row_i = A + i*m*8
    mov %rbp, %rax
    imul %r12, %rax
    add %r11, %rax
    mov %rax, %r14         # r14 = pointer to A row i

    # C_row_i = C + i*n*8
    mov %rbp, %rax
    imul %r13, %rax
    add %r10, %rax
    mov %rax, %r15         # r15 = pointer to C row i

    xor %rbx, %rbx          # j = 0 (loop over columns j, j <= i)

.Lcol_loop:
    cmp %rbp, %rbx
    jg .Lrow_next           # if j > i, stop (only lower triangle incl diag)

    # A_row_j = A + j*m*8
    mov %rbx, %rax
    imul %r12, %rax
    add %r11, %rax
    mov %rax, %rcx          # rcx = pointer to A row j (will advance)

    mov %r14, %rsi           # rsi = pointer to A row i (will advance)

    # accumulate dot product of A[i,:] and A[j,:] over m elements
    vxorpd %ymm4, %ymm4, %ymm4   # accumulator vector (4 doubles)
    xorpd %xmm5, %xmm5            # scalar accumulator tail

    mov %r9, %rdx            # k = m counter
    mov %rdx, %rax
    and $3, %rax              # remainder count (m % 4)
    sub %rax, %rdx             # rdx = m - (m%4), multiple of 4

    xor %rdi, %rdi             # k index in bytes offset accumulator (use as counter in elements)

.Lk_vec_loop:
    cmp %rdx, %rdi
    jge .Lk_vec_done
    vmovupd (%rsi,%rdi,8), %ymm6
    vmovupd (%rcx,%rdi,8), %ymm7
    vmulpd %ymm6, %ymm7, %ymm6
    vaddpd %ymm6, %ymm4, %ymm4
    add $4, %rdi
    jmp .Lk_vec_loop

.Lk_vec_done:
    # horizontal sum of ymm4 into xmm5-compatible scalar
    vextractf128 $1, %ymm4, %xmm6
    vaddpd %xmm6, %xmm4, %xmm4     # xmm4 low 2 doubles = sum of 4 lanes pairwise
    vhaddpd %xmm4, %xmm4, %xmm4    # xmm4[0] = total sum of vector part

    # scalar tail loop
.Lk_tail_loop:
    cmp %r9, %rdi
    jge .Lk_tail_done
    vmovsd (%rsi,%rdi,8), %xmm6
    vmovsd (%rcx,%rdi,8), %xmm7
    vmulsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    inc %rdi
    jmp .Lk_tail_loop

.Lk_tail_done:
    vaddsd %xmm5, %xmm4, %xmm4     # xmm4[0] now holds full dot product

    # result = alpha * dot
    vmulsd %xmm2, %xmm4, %xmm4

    # load C[i,j], compute beta*C[i,j] + result, store
    vmovsd (%r15,%rbx,8), %xmm6
    vmulsd %xmm3, %xmm6, %xmm6
    vaddsd %xmm6, %xmm4, %xmm4
    vmovsd %xmm4, (%r15,%rbx,8)

    inc %rbx
    jmp .Lcol_loop

.Lrow_next:
    inc %rbp
    jmp .Lrow_loop

.Ldone:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
