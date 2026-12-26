.globl gemver
.type gemver,@function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Args (SysV):
# rdi = n
# xmm0 = alpha
# xmm1 = beta
# rsi = A
# rdx = u1
# rcx = v1
# r8  = u2
# r9  = v2
# stack: w, x, y, z  (at 8, 16, 24, 32 from rsp at entry, after return addr)

gemver:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %rdi        # save n ; 7 pushes so far (56 bytes)
    sub $24, %rsp     # extra scratch (alpha,beta) + keep alignment; total pushed=56+24=80 (16-aligned)

    # Stack layout now:
    # 0(%rsp)  .. 16(%rsp) : scratch for alpha/beta (we'll use 0 and 8)
    # 24(%rsp) : saved n (from push %rdi)
    # 32(%rsp) : return address of caller (original 0(%rsp) before our prologue)
    # 40(%rsp) : w
    # 48(%rsp) : x
    # 56(%rsp) : y
    # 64(%rsp) : z
    #
    # Let's verify offsets: before any of our instructions, at function entry,
    # rsp points to return address (call_ret). Then:
    # push %rbx -> rsp -= 8 ; [rsp] = rbx, return addr now at 8(%rsp)
    # push %rbp -> return addr at 16(%rsp)
    # push %r12 -> return addr at 24(%rsp)
    # push %r13 -> return addr at 32(%rsp)
    # push %r14 -> return addr at 40(%rsp)
    # push %r15 -> return addr at 48(%rsp)
    # push %rdi -> return addr at 56(%rsp)
    # sub $24 -> return addr at 80(%rsp)
    #
    # original stack args (relative to return address at offset RA):
    # w at RA+8, x at RA+16, y at RA+24, z at RA+32
    # So: w at 80+8=88(%rsp), x at 96(%rsp), y at 104(%rsp), z at 112(%rsp)
    # saved n (from push %rdi) is at 24(%rsp) [since after push %rdi, it was at 0,
    #   then sub $24 moves it to 24(%rsp)]

    movsd %xmm0, 0(%rsp)    # save alpha
    movsd %xmm1, 8(%rsp)    # save beta

    movq 24(%rsp), %rbp     # n
    movq 88(%rsp), %r10     # w
    movq 96(%rsp), %r11     # x
    movq 104(%rsp), %r12    # y
    movq 112(%rsp), %r13    # z

    testq %rbp, %rbp
    jle .Ldone_all

    movq %rsi, %rbx       # A
    movq %rdx, %r14       # u1
    movq %rcx, %r15       # v1
    # u2 (r8), v2 (r9) keep as-is; rdi/rsi available for reuse now
    movq %r8, %rdi        # u2
    movq %r9, %rsi        # v2

    # ---- Step 1: A = A + u1*v1^T + u2*v2^T ----
    xorq %rax, %rax         # i = 0
.Lstep1_i:
    cmpq %rbp, %rax
    jge .Lstep1_done

    movsd (%r14,%rax,8), %xmm2   # u1[i]
    movsd (%rdi,%rax,8), %xmm3   # u2[i]
    movddup %xmm2, %xmm2
    movddup %xmm3, %xmm3
    vinsertf128 $1, %xmm2, %ymm2, %ymm2
    vinsertf128 $1, %xmm3, %ymm3, %ymm3

    movq %rax, %r8           # row index i
    imulq %rbp, %r8
    leaq (%rbx,%r8,8), %r9    # A + i*n  (row pointer)

    xorq %rcx, %rcx          # j = 0
    movq %rbp, %r8
    andq $-4, %r8             # n rounded down to multiple of 4

.Lstep1_j_vec:
    cmpq %r8, %rcx
    jge .Lstep1_j_tail
    vmovupd (%r9,%rcx,8), %ymm4         # A[i][j..j+3]
    vmovupd (%r15,%rcx,8), %ymm5        # v1[j..j+3]
    vmovupd (%rsi,%rcx,8), %ymm6        # v2[j..j+3]
    vmulpd %ymm2, %ymm5, %ymm5
    vmulpd %ymm3, %ymm6, %ymm6
    vaddpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%r9,%rcx,8)
    addq $4, %rcx
    jmp .Lstep1_j_vec

.Lstep1_j_tail:
    cmpq %rbp, %rcx
    jge .Lstep1_j_done
    movsd (%r9,%rcx,8), %xmm4
    movsd (%r15,%rcx,8), %xmm5
    movsd (%rsi,%rcx,8), %xmm6
    mulsd %xmm2, %xmm5
    mulsd %xmm3, %xmm6
    addsd %xmm5, %xmm4
    addsd %xmm6, %xmm4
    movsd %xmm4, (%r9,%rcx,8)
    incq %rcx
    jmp .Lstep1_j_tail

.Lstep1_j_done:
    incq %rax
    jmp .Lstep1_i

.Lstep1_done:
    vzeroupper

    # ---- Step 2: x = x + beta * A^T * y + z ----
    # x[j] += beta * sum_i A[i*n+j]*y[i] + z[j]
    movsd 8(%rsp), %xmm1    # beta
    xorq %rcx, %rcx          # j = 0
.Lstep2_j:
    cmpq %rbp, %rcx
    jge .Lstep2_done

    xorpd %xmm4, %xmm4        # acc = 0.0
    xorq %rax, %rax           # i = 0
.Lstep2_i:
    cmpq %rbp, %rax
    jge .Lstep2_i_done
    movq %rax, %r8
    imulq %rbp, %r8
    addq %rcx, %r8
    movsd (%rbx,%r8,8), %xmm5     # A[i][j]
    movsd (%r12,%rax,8), %xmm6    # y[i]
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    incq %rax
    jmp .Lstep2_i
.Lstep2_i_done:
    mulsd %xmm1, %xmm4            # beta * sum
    movsd (%r11,%rcx,8), %xmm5    # x[j]
    addsd %xmm5, %xmm4
    movsd (%r13,%rcx,8), %xmm6    # z[j]
    addsd %xmm6, %xmm4
    movsd %xmm4, (%r11,%rcx,8)
    incq %rcx
    jmp .Lstep2_j
.Lstep2_done:

    # ---- Step 3: w = w + alpha * A * x ----
    movsd 0(%rsp), %xmm0       # alpha (scalar, keep in xmm0 low lane)

    xorq %rax, %rax            # i = 0
.Lstep3_i:
    cmpq %rbp, %rax
    jge .Lstep3_done

    movq %rax, %r8
    imulq %rbp, %r8
    leaq (%rbx,%r8,8), %r9      # row pointer A + i*n

    vxorpd %ymm2, %ymm2, %ymm2  # acc vector = 0
    xorq %rcx, %rcx
    movq %rbp, %r8
    andq $-4, %r8

.Lstep3_j_vec:
    cmpq %r8, %rcx
    jge .Lstep3_j_tail
    vmovupd (%r9,%rcx,8), %ymm3
    vmovupd (%r11,%rcx,8), %ymm4
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    addq $4, %rcx
    jmp .Lstep3_j_vec

.Lstep3_j_tail:
    # horizontal sum ymm2 into xmm2 scalar
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    haddpd %xmm2, %xmm2         # xmm2[0] = sum of 4 lanes

.Lstep3_j_scalar:
    cmpq %rbp, %rcx
    jge .Lstep3_j_tail_done
    movsd (%r9,%rcx,8), %xmm3
    movsd (%r11,%rcx,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    incq %rcx
    jmp .Lstep3_j_scalar
.Lstep3_j_tail_done:

    mulsd %xmm0, %xmm2           # alpha * dot
    movsd (%r10,%rax,8), %xmm3   # w[i]
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r10,%rax,8)

    incq %rax
    jmp .Lstep3_i

.Lstep3_done:
    vzeroupper
    add $24, %rsp
    pop %rdi
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.Ldone_all:
    add $24, %rsp
    pop %rdi
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
