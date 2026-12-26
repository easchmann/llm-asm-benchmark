.text
.globl gemm
.type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
# Computes: C = alpha * A * B + beta * C
# A is ni x nk, B is nk x nj, C is ni x nj, all row-major.
#
# System V calling convention:
#   rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B

gemm:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r11
    push %r10

    # Global register assignments (callee-saved, preserved for entire function)
    mov %rdi, %r12          # r12 = ni
    mov %rsi, %r13          # r13 = nj
    mov %rdx, %r14          # r14 = nk
    mov %rcx, %r15          # r15 = C base
    mov %r8, %rbx           # rbx  = A base
                            # r9   = B base (caller-saved, unchanged)

    # Broadcast scalars to full YMM
    movddup %xmm0, %ymm0    # ymm0 = [alpha, alpha, alpha, alpha]
    movddup %xmm1, %ymm1    # ymm1 = [beta,  beta,  beta,  beta]

    # ===== Outer loop: over rows i =====
    xor %eax, %eax
.Li_loop:
    # r10 = &A[i][0] = A + i * nk * 8
    mov %rax, %rcx
    imul %rcx, %r14
    lea (%rbx, %rcx, 8), %r10

    # r11 = &C[i][0] = C + i * nj * 8
    mov %rax, %rcx
    imul %rcx, %r13
    lea (%r15, %rcx, 8), %r11

    # ===== Vector j-loop: process 4 columns at a time =====
    xor %r8d, %r8d           # r8 = jb (j offset in elements)
.Lvec_j:
    lea (%r8, $4), %rcx
    cmpq %r13, %rcx
    ja .Lscalar_j            # jb + 4 > nj, switch to scalar

    # Accumulate dot product: acc = sum_k A[i][k] * B[k][jb..jb+3]
    vxorpd %ymm3, %ymm3
    xor %ecx, %ecx           # k = 0
.Lk_vec:
    # Broadcast A[i][k]
    movsd (%r10, %rcx, 8), %xmm2
    movddup %xmm2, %ymm2

    # Compute &B[k][jb] = B + (k*nj + jb) * 8
    mov %rcx, %rdx
    imul %rdx, %r13
    addq %r8, %rdx
    lea (%r9, %rdx, 8), %rdx

    # FMA-style: acc += A[i][k] * B[k][jb..jb+3]
    vmulpd (%rdx), %ymm2, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3

    incq %rcx
    cmpq %r14, %rcx
    jb .Lk_vec

    # C[i][jb..jb+3] = alpha * acc + beta * C[i][jb..jb+3]
    vmulpd %ymm0, %ymm3, %ymm4
    vmulpd %ymm1, (%r11, %r8, 8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm4
    movupd %ymm4, (%r11, %r8, 8)

    addq $4, %r8
    jmp .Lvec_j

    # ===== Scalar j-tail: remaining columns one at a time =====
.Lscalar_j:
.Lscalar_j_loop:
    cmpq %r13, %r8
    jae .Lnext_i

    # Scalar dot product: acc = sum_k A[i][k] * B[k][jb]
    xorpd %xmm3, %xmm3
    xor %ecx, %ecx           # k = 0
.Lk_scalar:
    movsd (%r10, %rcx, 8), %xmm2

    # &B[k][jb] = B + (k*nj + jb) * 8
    mov %rcx, %rdx
    imul %rdx, %r13
    addq %r8, %rdx
    lea (%r9, %rdx, 8), %rdx

    mulsd (%rdx), %xmm2
    addsd %xmm2, %xmm3

    incq %rcx
    cmpq %r14, %rcx
    jb .Lk_scalar

    # C[i][jb] = alpha * acc + beta * C[i][jb]
    movsd (%r11, %r8, 8), %xmm4
    mulsd %xmm1, %xmm4       # xmm4 = beta * C[i][jb]
    mulsd %xmm0, %xmm3       # xmm3 = alpha * acc
    addsd %xmm3, %xmm4       # xmm4 = alpha*acc + beta*C
    movsd %xmm4, (%r11, %r8, 8)

    incq %r8
    jmp .Lscalar_j_loop

    # ===== Next row =====
.Lnext_i:
    incq %rax
    cmpq %r12, %rax
    jb .Li_loop

    # Epilogue
    vzeroupper
    pop %r10
    pop %r11
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size gemm, .-gemm
