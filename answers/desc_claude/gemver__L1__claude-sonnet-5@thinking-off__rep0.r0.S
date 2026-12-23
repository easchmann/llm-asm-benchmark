# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Incoming registers:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = u1
#   rcx = v1
#   r8  = u2
#   r9  = v2
#   8(rsp)  = w   (before our prologue pushes)
#   16(rsp) = x
#   24(rsp) = y
#   32(rsp) = z

    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    # 6 pushes => 48 bytes offset added to original stack arg positions
    movq 56(%rsp), %r10     # w
    movq 64(%rsp), %r11     # x
    movq 72(%rsp), %rbp     # y
    movq 80(%rsp), %rbx     # z

    testq %rdi, %rdi
    jle .Lgemver_done

    movq %rdi, %r12         # n (persistent)
    movq %rsi, %r13         # A
    movq %rdx, %r14         # u1
    movq %rcx, %r15         # v1
    # keep u2 in r8, v2 in r9 (not reused for anything else below)

    vmovsd %xmm0, -8(%rsp)  # spill alpha (we have red zone / use local stack slot area)
    vmovsd %xmm1, -16(%rsp) # spill beta

    # ---------------- Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ----------------
    xorq %rax, %rax             # i = 0
.Ls1_row:
    cmpq %r12, %rax
    jge .Ls1_done

    vbroadcastsd (%r14,%rax,8), %ymm4   # u1[i] broadcast
    vbroadcastsd (%r8,%rax,8), %ymm5    # u2[i] broadcast
    vmovsd (%r14,%rax,8), %xmm8
    vmovsd (%r8,%rax,8), %xmm9

    movq %rax, %rdx
    imulq %r12, %rdx
    leaq (%r13,%rdx,8), %rsi      # &A[i*n]

    xorq %rcx, %rcx               # j = 0
    movq %r12, %rdx
    andq $-4, %rdx                # n4 = n & ~3

.Ls1_col4:
    cmpq %rdx, %rcx
    jge .Ls1_coltail
    vmovupd (%r15,%rcx,8), %ymm0     # v1[j..j+3]
    vmovupd (%r9,%rcx,8), %ymm1      # v2[j..j+3]
    vmovupd (%rsi,%rcx,8), %ymm2     # A[i][j..j+3]
    vmulpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm5, %ymm1, %ymm1
    vaddpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)
    addq $4, %rcx
    jmp .Ls1_col4

.Ls1_coltail:
    cmpq %r12, %rcx
    jge .Ls1_rownext
    vmovsd (%r15,%rcx,8), %xmm0
    vmovsd (%r9,%rcx,8), %xmm1
    vmovsd (%rsi,%rcx,8), %xmm2
    vmulsd %xmm8, %xmm0, %xmm0
    vmulsd %xmm9, %xmm1, %xmm1
    vaddsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi,%rcx,8)
    incq %rcx
    jmp .Ls1_coltail

.Ls1_rownext:
    incq %rax
    jmp .Ls1_row
.Ls1_done:

    # ---------------- Step 2: x[i] += beta * sum_j A[j][i]*y[j] ----------------
    # Column access of A -> do scalar accumulation per i, loop j inner (strided),
    # but better: compute per-row contribution to all x[i] at once (row-major friendly):
    # x[i] += beta * sum_j A[j][i] * y[j]
    #   => for each j: tmp = beta*y[j]; for each i: x[i] += tmp * A[j][i]
    # This is row-major friendly (streams A rows contiguously).

    vmovsd -16(%rsp), %xmm1      # beta
    xorq %rcx, %rcx              # j = 0
.Ls2_j:
    cmpq %r12, %rcx
    jge .Ls2_done

    vmovsd (%rbp,%rcx,8), %xmm2   # y[j]
    vmulsd %xmm1, %xmm2, %xmm2    # tmp = beta*y[j]
    vbroadcastsd %xmm2, %ymm3
    vmovsd %xmm2, %xmm8           # scalar tmp for tail

    movq %rcx, %rdx
    imulq %r12, %rdx
    leaq (%r13,%rdx,8), %rsi       # &A[j*n]

    xorq %rax, %rax                # i = 0
    movq %r12, %rdx
    andq $-4, %rdx

.Ls2_i4:
    cmpq %rdx, %rax
    jge .Ls2_itail
    vmovupd (%rsi,%rax,8), %ymm0      # A[j][i..i+3]
    vmovupd (%r11,%rax,8), %ymm2      # x[i..i+3]
    vmulpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq $4, %rax
    jmp .Ls2_i4

.Ls2_itail:
    cmpq %r12, %rax
    jge .Ls2_jnext
    vmovsd (%rsi,%rax,8), %xmm0
    vmovsd (%r11,%rax,8), %xmm2
    vmulsd %xmm8, %xmm0, %xmm0
    vaddsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%r11,%rax,8)
    incq %rax
    jmp .Ls2_itail

.Ls2_jnext:
    incq %rcx
    jmp .Ls2_j
.Ls2_done:

    # ---------------- Step 3: x[i] += z[i] ----------------
    xorq %rax, %rax
    movq %r12, %rdx
    andq $-4, %rdx
.Ls3_4:
    cmpq %rdx, %rax
    jge .Ls3_tail
    vmovupd (%r11,%rax,8), %ymm0
    vmovupd (%rbx,%rax,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    addq $4, %rax
    jmp .Ls3_4
.Ls3_tail:
    cmpq %r12, %rax
    jge .Ls3_done
    vmovsd (%r11,%rax,8), %xmm0
    vmovsd (%rbx,%rax,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r11,%rax,8)
    incq %rax
    jmp .Ls3_tail
.Ls3_done:

    # ---------------- Step 4: w[i] += alpha * sum_j A[i][j]*x[j] ----------------
    vmovsd -8(%rsp), %xmm1        # alpha
    xorq %rax, %rax               # i = 0
.Ls4_row:
    cmpq %r12, %rax
    jge .Ls4_done

    movq %rax, %rdx
    imulq %r12, %rdx
    leaq (%r13,%rdx,8), %rsi       # &A[i*n]

    vxorpd %ymm2, %ymm2, %ymm2     # acc vector
    xorq %rcx, %rcx
    movq %r12, %rdx
    andq $-4, %rdx

.Ls4_col4:
    cmpq %rdx, %rcx
    jge .Ls4_reduce
    vmovupd (%rsi,%rcx,8), %ymm0
    vmovupd (%r11,%rcx,8), %ymm3
    vmulpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2
    addq $4, %rcx
    jmp .Ls4_col4

.Ls4_reduce:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2     # scalar sum in low 64 bits of xmm2

.Ls4_coltail:
    cmpq %r12, %rcx
    jge .Ls4_combine
    vmovsd (%rsi,%rcx,8), %xmm0
    vmovsd (%r11,%rcx,8), %xmm3
    vmulsd %xmm3, %xmm0, %xmm0
    vaddsd %xmm0, %xmm2, %xmm2
    incq %rcx
    jmp .Ls4_coltail

.Ls4_combine:
    vmulsd %xmm1, %xmm2, %xmm2      # alpha * sum
    vmovsd (%r10,%rax,8), %xmm0     # w[i]
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%rax,8)

    incq %rax
    jmp .Ls4_row
.Ls4_done:

.Lgemver_done:
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gemver, .-gemver
