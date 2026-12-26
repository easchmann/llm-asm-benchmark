# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Arguments (SysV AMD64):
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   xmm0 = alpha
#   xmm1 = beta
#   rcx = C
#   r8  = A
#   r9  = B
#
# Layout: C is ni x nj, A is ni x nk, B is nk x nj, all row-major.

    .text
    .globl gemm
    .type gemm, @function

gemm:
    # Save callee-saved registers we need
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    # Keep args in stable registers
    movq %rdi, %r10      # ni
    movq %rsi, %r11      # nj
    movq %rdx, %r12      # nk
    movq %rcx, %r13      # C
    movq %r8,  %r14      # A
    movq %r9,  %r15      # B

    # Save alpha/beta scalar doubles on stack (we'll broadcast as needed)
    movsd %xmm0, -8(%rsp)
    movsd %xmm1, -16(%rsp)

    testq %r10, %r11
    jz .Lret
    testq %r10, %r10
    jz .Lret
    testq %r11, %r11
    jz .Lret
    testq %r12, %r12
    jz .Lret

    xorq %rbx, %rbx       # i = 0

.Lrow_loop:
    # Compute pointer to C row i: Crow = C + i*nj*8
    movq %rbx, %rax
    imulq %r11, %rax
    leaq (%r13,%rax,8), %rbp   # rbp = Crow pointer

    # ---- Step 1: C[i][j] = beta * C[i][j] for all j ----
    movsd -16(%rsp), %xmm1
    vbroadcastsd %xmm1, %ymm1    # ymm1 = beta broadcast

    xorq %rcx, %rcx       # j = 0
    movq %r11, %rdx
    andq $-4, %rdx         # nj rounded down to multiple of 4

.Lscale_vec:
    cmpq %rdx, %rcx
    jge .Lscale_tail
    vmovupd (%rbp,%rcx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rbp,%rcx,8)
    addq $4, %rcx
    jmp .Lscale_vec

.Lscale_tail:
    cmpq %r11, %rcx
    jge .Lscale_done
    movsd (%rbp,%rcx,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%rbp,%rcx,8)
    incq %rcx
    jmp .Lscale_tail

.Lscale_done:

    # ---- Step 2: for k in 0..nk-1: C[i][j] += alpha * A[i][k] * B[k][j] ----
    # Arow = A + i*nk*8
    movq %rbx, %rax
    imulq %r12, %rax
    leaq (%r14,%rax,8), %r9    # r9 = Arow pointer (reuse r9, saved B base is in r15)

    movsd -8(%rsp), %xmm0
    vbroadcastsd %xmm0, %ymm0    # ymm0 = alpha broadcast (constant across k loop)

    xorq %rsi, %rsi        # k = 0

.Lk_loop:
    cmpq %r12, %rsi
    jge .Lk_done

    # scalar = alpha * A[i][k]
    movsd (%r9,%rsi,8), %xmm3
    mulsd %xmm0, %xmm3
    vbroadcastsd %xmm3, %ymm3    # ymm3 = alpha*A[i][k] broadcast

    # Brow = B + k*nj*8
    movq %rsi, %rax
    imulq %r11, %rax
    leaq (%r15,%rax,8), %rdi    # rdi = Brow pointer

    xorq %rcx, %rcx       # j = 0
    movq %r11, %rdx
    andq $-4, %rdx

.Linner_vec:
    cmpq %rdx, %rcx
    jge .Linner_tail
    vmovupd (%rbp,%rcx,8), %ymm4
    vmovupd (%rdi,%rcx,8), %ymm5
    vmulpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm4, %ymm5, %ymm4
    vmovupd %ymm4, (%rbp,%rcx,8)
    addq $4, %rcx
    jmp .Linner_vec

.Linner_tail:
    cmpq %r11, %rcx
    jge .Linner_done
    movsd (%rbp,%rcx,8), %xmm4
    movsd (%rdi,%rcx,8), %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, (%rbp,%rcx,8)
    incq %rcx
    jmp .Linner_tail

.Linner_done:
    incq %rsi
    jmp .Lk_loop

.Lk_done:
    incq %rbx
    cmpq %r10, %rbx
    jl .Lrow_loop

.Lret:
    vzeroupper
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size gemm, .-gemm
