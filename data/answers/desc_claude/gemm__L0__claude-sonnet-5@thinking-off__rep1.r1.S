.text
.globl gemm
.type gemm, @function
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Args (SysV):
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   xmm0 = alpha
#   xmm1 = beta
#   rcx = C
#   r8  = A
#   r9  = B

gemm:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save args into stable registers
    movq %rdi, %r10        # r10 = ni
    movq %rsi, %r11        # r11 = nj
    movq %rdx, %r12        # r12 = nk
    movq %rcx, %r13        # r13 = C
    movq %r8,  %r14        # r14 = A
    movq %r9,  %r15        # r15 = B

    # keep scalar alpha/beta safe in xmm8/xmm9 (not clobbered by anything else)
    vmovsd %xmm0, %xmm0, %xmm8   # xmm8 = alpha (scalar)
    vmovsd %xmm1, %xmm1, %xmm9   # xmm9 = beta (scalar)

    # broadcast beta into ymm3 for the *= beta loop
    vmovddup %xmm9, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3   # ymm3 = beta broadcast (4x)

    testq %r10, %r10
    jle .Ldone
    testq %r11, %r11
    jle .Ldone

    xorq %rbx, %rbx          # i = 0
.Li_loop:
    cmpq %r10, %rbx
    jge .Ldone

    # row_C = C + i*nj
    movq %rbx, %rax
    imulq %r11, %rax
    leaq (%r13,%rax,8), %r8    # r8 = pointer to C row

    # row_A = A + i*nk
    movq %rbx, %rax
    imulq %r12, %rax
    leaq (%r14,%rax,8), %r9    # r9 = pointer into A row

    # ---- Step 1: C[i*nj + j] *= beta ----
    movq %r8, %rdx            # rdx = cursor over C row
    movq %r11, %rcx           # rcx = nj remaining
.Lbeta_loop_avx:
    cmpq $4, %rcx
    jl .Lbeta_loop_tail
    vmovupd (%rdx), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx)
    addq $32, %rdx
    subq $4, %rcx
    jmp .Lbeta_loop_avx
.Lbeta_loop_tail:
    testq %rcx, %rcx
    jz .Lbeta_done
.Lbeta_loop_scalar:
    vmovsd (%rdx), %xmm4
    vmulsd %xmm9, %xmm4, %xmm4
    vmovsd %xmm4, (%rdx)
    addq $8, %rdx
    decq %rcx
    jnz .Lbeta_loop_scalar
.Lbeta_done:

    testq %r12, %r12
    jle .Lk_done_outer

    # ---- Step 2: for k in 0..nk: C row += alpha * A[i,k] * B row k ----
    xorq %rax, %rax           # k = 0
.Lk_loop:
    cmpq %r12, %rax
    jge .Lk_done_outer

    # load A[i*nk + k], multiply by alpha, broadcast to ymm5
    vmovsd (%r9,%rax,8), %xmm4
    vmulsd %xmm8, %xmm4, %xmm4   # xmm4 = alpha * A[i,k]
    vmovddup %xmm4, %xmm5
    vinsertf128 $1, %xmm5, %ymm5, %ymm5   # ymm5 = broadcast 4x

    # row_B = B + k*nj
    movq %rax, %rdi
    imulq %r11, %rdi
    leaq (%r15,%rdi,8), %rdi
    movq %rdi, %r8             # r8 = pointer to B row k (reuse r8; row_C recomputed below each k)

    # row_C cursor (recompute each k since r9 would be overwritten by A row... keep in separate reg)
    movq %rbx, %rdi
    imulq %r11, %rdi
    leaq (%r13,%rdi,8), %rdi   # rdi = pointer to C row i (reset each k)

    movq %r11, %rcx            # nj remaining
.Lj_loop_avx:
    cmpq $4, %rcx
    jl .Lj_loop_tail
    vmovupd (%r8), %ymm6
    vmovupd (%rdi), %ymm7
    vfmadd231pd %ymm5, %ymm6, %ymm7
    vmovupd %ymm7, (%rdi)
    addq $32, %r8
    addq $32, %rdi
    subq $4, %rcx
    jmp .Lj_loop_avx
.Lj_loop_tail:
    testq %rcx, %rcx
    jz .Lj_done
.Lj_loop_scalar:
    vmovsd (%r8), %xmm6
    vmovsd (%rdi), %xmm7
    vfmadd231sd %xmm5, %xmm6, %xmm7
    vmovsd %xmm7, (%rdi)
    addq $8, %r8
    addq $8, %rdi
    decq %rcx
    jnz .Lj_loop_scalar
.Lj_done:

    incq %rax
    jmp .Lk_loop
.Lk_done_outer:

    incq %rbx
    jmp .Li_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    vzeroupper
    ret

.size gemm, .-gemm
