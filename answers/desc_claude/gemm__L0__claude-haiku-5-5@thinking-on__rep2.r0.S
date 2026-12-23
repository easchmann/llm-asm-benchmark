    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Arguments:  rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta,
#             rcx=C, r8=A, r9=B
#
# Register use:
#   rbx  = rows remaining (i)
#   r10  = pointer to current row of C
#   r11  = pointer to current row of A
#   r14  = base of B
#   rdi  = pointer to current row k of B
#   r12  = nj
#   r13  = nk
#   r15  = nj*8 (row stride of B and C, in bytes)
#   rsi  = nj rounded down to an even number (packed loop limit)
#   rbp  = k
#   rax  = j
#
# Arithmetic order matches the reference exactly for each element:
#   C = C*beta, then for each k: C = C + (alpha*A[i,k])*B[k,j]

gemm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbx          # ni
    mov %rsi, %r12          # nj
    mov %rdx, %r13          # nk
    mov %rcx, %r10          # C row pointer
    mov %r8,  %r11          # A row pointer
    mov %r9,  %r14          # B base

    mov %r12, %r15
    shl $3, %r15            # r15 = nj*8
    mov %r12, %rsi
    and $-2, %rsi           # rsi = nj & ~1

    unpcklpd %xmm1, %xmm1   # xmm1 = {beta, beta}

.Lrow:
    test %rbx, %rbx
    jz .Ldone

    # ---- C[i,:] *= beta ----
    xor %eax, %eax
.Lbeta2:
    cmp %rsi, %rax
    jge .Lbeta1
    movupd (%r10,%rax,8), %xmm2
    mulpd %xmm1, %xmm2
    movupd %xmm2, (%r10,%rax,8)
    add $2, %rax
    jmp .Lbeta2
.Lbeta1:
    cmp %r12, %rax
    jge .Lbeta_done
    movsd (%r10,%rax,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r10,%rax,8)
.Lbeta_done:

    # ---- C[i,:] += alpha*A[i,k]*B[k,:] for each k ----
    mov %r14, %rdi          # B row pointer for k = 0
    xor %ebp, %ebp          # k = 0
.Lk:
    cmp %r13, %rbp
    jge .Lk_done

    movsd (%r11,%rbp,8), %xmm2   # A[i,k]
    mulsd %xmm0, %xmm2           # t = alpha * A[i,k]
    unpcklpd %xmm2, %xmm2        # xmm2 = {t, t}

    xor %eax, %eax
.Lj2:
    cmp %rsi, %rax
    jge .Lj1
    movupd (%rdi,%rax,8), %xmm3  # B[k, j..j+1]
    mulpd %xmm2, %xmm3           # t * B
    movupd (%r10,%rax,8), %xmm4  # C[i, j..j+1]
    addpd %xmm3, %xmm4
    movupd %xmm4, (%r10,%rax,8)
    add $2, %rax
    jmp .Lj2
.Lj1:
    cmp %r12, %rax
    jge .Lj_done
    movsd (%rdi,%rax,8), %xmm3
    mulsd %xmm2, %xmm3
    movsd (%r10,%rax,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r10,%rax,8)
.Lj_done:

    add %r15, %rdi              # next row of B
    inc %rbp
    jmp .Lk

.Lk_done:
    lea (%r11,%r13,8), %r11     # A row += nk*8
    add %r15, %r10              # C row += nj*8
    dec %rbx
    jmp .Lrow

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
