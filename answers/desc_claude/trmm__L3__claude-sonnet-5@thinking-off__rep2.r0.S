.text
.globl trmm
.type trmm, @function
# void trmm(long m, long n, double alpha, const double *A, double *B)
# System V AMD64: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# A is unit lower triangular (m x m), row-major: A[k][i] used only for k > i,
# diagonal is implicit 1.
# B is m x n, row-major, input/output.
#
# Computes: B := alpha * A^T * B
#   result[i][j] = B[i][j] + sum_{k>i} A[k][i] * B[k][j]   (then scale by alpha)
#
# Processing rows i in ascending order lets us read original (unmodified)
# B[k][*] for k > i while writing row i.

trmm:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r8        # m
    mov %rsi, %r9        # n
    mov %rdx, %r10       # A
    mov %rcx, %r11       # B

    # broadcast alpha into ymm1 (4 copies) and keep xmm0 usable for scalar path
    vmovddup %xmm0, %xmm1               # xmm1 = [alpha, alpha]
    vinsertf128 $1, %xmm1, %ymm1, %ymm1 # ymm1 = [alpha x4]

    xor %rax, %rax        # i = 0
.Lrow_loop:
    cmp %r8, %rax
    jge .Ldone

    # B_row_i base = B + i*n*8
    mov %rax, %r12
    imul %r9, %r12
    shl $3, %r12
    add %r11, %r12        # r12 = &B[i][0]

    xor %rbx, %rbx         # j = 0

.Lcol_loop:
    mov %r9, %rcx
    sub %rbx, %rcx
    cmp $4, %rcx
    jl .Lcol_scalar_setup

    vmovupd (%r12,%rbx,8), %ymm2   # acc = B[i][j..j+3]

    lea 1(%rax), %r13      # k = i+1
.Lk_loop_vec:
    cmp %r8, %r13
    jge .Lk_loop_vec_done

    # addr A[k][i] = A + (k*m + i)*8
    mov %r13, %r14
    imul %r8, %r14
    add %rax, %r14
    vmovsd (%r10,%r14,8), %xmm3
    vmovddup %xmm3, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3   # broadcast A[k][i]

    # addr B[k][j] = B + (k*n + j)*8
    mov %r13, %r15
    imul %r9, %r15
    add %rbx, %r15
    vmovupd (%r11,%r15,8), %ymm4

    vfmadd231pd %ymm4, %ymm3, %ymm2

    inc %r13
    jmp .Lk_loop_vec

.Lk_loop_vec_done:
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%rbx,8)

    add $4, %rbx
    jmp .Lcol_loop

.Lcol_scalar_setup:
    cmp %r9, %rbx
    jge .Lrow_next

    vmovsd (%r12,%rbx,8), %xmm2

    lea 1(%rax), %r13
.Lk_loop_scalar:
    cmp %r8, %r13
    jge .Lk_loop_scalar_done

    mov %r13, %r14
    imul %r8, %r14
    add %rax, %r14
    vmovsd (%r10,%r14,8), %xmm3

    mov %r13, %r15
    imul %r9, %r15
    add %rbx, %r15
    vmovsd (%r11,%r15,8), %xmm4

    vfmadd231sd %xmm4, %xmm3, %xmm2

    inc %r13
    jmp .Lk_loop_scalar

.Lk_loop_scalar_done:
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r12,%rbx,8)

    inc %rbx
    jmp .Lcol_scalar_setup

.Lrow_next:
    inc %rax
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size trmm, .-trmm
