.text
.globl gemm
.type gemm, @function

# gemm(long ni, long nj, long nk, double alpha, double beta,
#       double *C, const double *A, const double *B)
# SysV:
#   rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta,
#   rcx=C, r8=A, r9=B

gemm:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # 64-byte spill area at [rsp, rsp+64)
    # 0: ni 8: nj 16: nk 24: C 32: A 40: B 48: alpha 56: beta
    sub $64, %rsp

    mov %rdi,  0(%rsp)
    mov %rsi,  8(%rsp)
    mov %rdx, 16(%rsp)
    mov %rcx, 24(%rsp)
    mov %r8,  32(%rsp)
    mov %r9,  40(%rsp)
    movsd %xmm0, 48(%rsp)
    movsd %xmm1, 56(%rsp)

    # ---- Phase 1: C = beta * C ----
    mov 24(%rsp), %rdi
    mov 0(%rsp), %rax
    imul 8(%rsp), %rax         # total = ni*nj
    vbroadcastsd 56(%rsp), %ymm15

    xor %r9, %r9               # idx

.Lscale_cont:
    mov %rax, %r10
    sub %r9, %r10              # remaining
    cmp $8, %r10
    jb .Lscale_end

    # 8 elements at a time (2 ymm)
    vmovupd (%rdi), %ymm0
    vmovupd 32(%rdi), %ymm1
    vmulpd %ymm15, %ymm0, %ymm0
    vmulpd %ymm15, %ymm1, %ymm1
    vmovupd %ymm0, (%rdi)
    vmovupd %ymm1, 32(%rdi)
    add $64, %rdi
    add $8, %r9
    jmp .Lscale_cont

.Lscale_end:
    cmp %rax, %r9
    jae .Lscale_done
.Lscale1:
    vmovsd (%rdi), %xmm0
    vmulsd %xmm0, %xmm15, %xmm0
    vmovsd %xmm0, (%rdi)
    add $8, %rdi
    inc %r9
    cmp %rax, %r9
    jb .Lscale1

.Lscale_done:
    # ---- Phase 2: C[i][j] += alpha * sum_k A[i][k]*B[k][j] ----
    vbroadcastsd 48(%rsp), %ymm14      # alpha

    xor %r12, %r12
.Lrow:
    cmp 0(%rsp), %r12
    jge .Ldone

    mov 24(%rsp), %rdi
    mov %r12, %rax
    imul 8(%rsp), %rax
    lea (%rdi, %rax, 8), %rdi          # &C[i][0]

    mov 32(%rsp), %r8
    mov %r12, %rax
    imul 16(%rsp), %rax
    lea (%r8, %rax, 8), %r8            # &A[i][0]

    mov 40(%rsp), %r9                  # &B[0][0], advances per k

    xor %r13, %r13                     # k
.Lk:
    cmp 16(%rsp), %r13
    jge .Lrow_end

    # a = A[i][k]
    vbroadcastsd (%r8), %ymm13
    add $8, %r8

    # r10 = &B[k][0]; advance r9 by nj*8
    mov %r9, %r10
    mov 8(%rsp), %r11                  # r11 = nj
    lea (%r9, %r11, 8), %r9

    inc %r13

    xor %r14, %r14                     # j
.Lj:
    cmp %r11, %r14
    jge .Lk

    mov %r11, %r15
    sub %r14, %r15
    cmp $8, %r15
    jb .Lj1

    # 8-wide
    vmovupd (%r10, %r14, 8), %ymm0
    vmovupd 32(%r10, %r14, 8), %ymm1
    vmulpd %ymm13, %ymm0, %ymm0
    vmulpd %ymm13, %ymm1, %ymm1
    vmulpd %ymm14, %ymm0, %ymm0
    vmulpd %ymm14, %ymm1, %ymm1
    vaddpd (%rdi, %r14, 8), %ymm0, %ymm0
    vaddpd 32(%rdi, %r14, 8), %ymm1, %ymm1
    vmovupd %ymm0, (%rdi, %r14, 8)
    vmovupd %ymm1, 32(%rdi, %r14, 8)
    add $8, %r14
    jmp .Lj

.Lj1:
    vmovsd (%r10, %r14, 8), %xmm0
    vmulsd %xmm13, %xmm0, %xmm0
    vmulsd %xmm14, %xmm0, %xmm0
    vaddsd (%rdi, %r14, 8), %xmm0, %xmm0
    vmovsd %xmm0, (%rdi, %r14, 8)
    inc %r14
    jmp .Lj

.Lrow_end:
    inc %r12
    jmp .Lrow

.Ldone:
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    vzeroupper
    ret

.size gemm, .-gemm
