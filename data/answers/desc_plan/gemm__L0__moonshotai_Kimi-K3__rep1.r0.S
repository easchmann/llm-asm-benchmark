    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# SysV AMD64 args:
#   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
#   rcx = C, r8 = A, r9 = B
#
# Register use:
#   rdi/rsi/rdx = loop bounds (unchanged), r9 = B base (unchanged)
#   ymm4 = alpha x4 (xmm4 = scalar alpha), ymm5 = beta x4 (xmm5 = scalar beta)
#   r15 = nj*8 (C/B row stride), rbp = nk*8 (A row stride), r11 = nj & -4
#   rbx = i, r12 = k, r13 = current C row, r14 = current A row
#   rax = j, r10 = current B row, ymm6 = alpha*A[i,k] x4, ymm7 = scratch

gemm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    vbroadcastsd %xmm0, %ymm4       # alpha broadcast (xmm4 = scalar alpha)
    vbroadcastsd %xmm1, %ymm5       # beta  broadcast (xmm5 = scalar beta)

    mov %rsi, %r15                  # r15 = nj * 8
    shl $3, %r15
    mov %rdx, %rbp                  # rbp = nk * 8
    shl $3, %rbp
    mov %rsi, %r11                  # r11 = nj rounded down to multiple of 4
    and $-4, %r11
    mov %rcx, %r13                  # r13 = C row pointer
    mov %r8, %r14                   # r14 = A row pointer
    xor %ebx, %ebx                  # i = 0

.Li_loop:
    cmp %rdi, %rbx
    jge .Ldone

    # ---- Phase 1: C[i*nj + j] *= beta for all j ----
    xor %eax, %eax                  # j = 0
.Lbeta_vec:
    cmp %r11, %rax
    jge .Lbeta_tail
    vmovupd (%r13,%rax,8), %ymm7
    vmulpd %ymm5, %ymm7, %ymm7
    vmovupd %ymm7, (%r13,%rax,8)
    add $4, %rax
    jmp .Lbeta_vec
.Lbeta_tail:
    cmp %rsi, %rax
    jge .Lbeta_done
    vmovsd (%r13,%rax,8), %xmm7
    vmulsd %xmm5, %xmm7, %xmm7
    vmovsd %xmm7, (%r13,%rax,8)
    add $1, %rax
    jmp .Lbeta_tail
.Lbeta_done:

    # ---- Phase 2: C[i*nj + j] += alpha * A[i*nk+k] * B[k*nj+j] ----
    xor %r12d, %r12d                # k = 0
    mov %r9, %r10                   # r10 = B row pointer (row k)
.Lk_loop:
    cmp %rdx, %r12
    jge .Lk_done

    vmulsd (%r14,%r12,8), %xmm4, %xmm6   # xmm6 = alpha * A[i*nk+k]
    vbroadcastsd %xmm6, %ymm6            # ymm6 = that value in all 4 lanes

    xor %eax, %eax                  # j = 0
.Lacc_vec:
    cmp %r11, %rax
    jge .Lacc_tail
    vmulpd (%r10,%rax,8), %ymm6, %ymm7   # ymm7 = alpha*A[i,k] * B[k,j..j+3]
    vaddpd (%r13,%rax,8), %ymm7, %ymm7   # ymm7 += C[i,j..j+3]
    vmovupd %ymm7, (%r13,%rax,8)
    add $4, %rax
    jmp .Lacc_vec
.Lacc_tail:
    cmp %rsi, %rax
    jge .Lacc_done
    vmovsd (%r10,%rax,8), %xmm7
    vmulsd %xmm6, %xmm7, %xmm7
    vaddsd (%r13,%rax,8), %xmm7, %xmm7
    vmovsd %xmm7, (%r13,%rax,8)
    add $1, %rax
    jmp .Lacc_tail
.Lacc_done:

    add %r15, %r10                  # next B row
    add $1, %r12                    # k++
    jmp .Lk_loop
.Lk_done:

    add %r15, %r13                  # next C row
    add %rbp, %r14                  # next A row
    add $1, %rbx                    # i++
    jmp .Li_loop

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
