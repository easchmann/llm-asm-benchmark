    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# rdi = n
# xmm0 = alpha
# xmm1 = beta
# rsi = A
# rdx = u1
# rcx = v1
# r8  = u2
# r9  = v2
# 8(%rsp)  = w
# 16(%rsp) = x
# 24(%rsp) = y
# 32(%rsp) = z

gemver:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # load stack args (relative to %rbp: return addr at 8, args from 16)
    mov     16(%rbp), %r10          # w
    mov     24(%rbp), %r11          # x
    mov     32(%rbp), %r14          # y
    mov     40(%rbp), %r15          # z

    test    %rdi, %rdi
    jle     .Ldone

    # keep alpha/beta broadcast in ymm14/ymm15 (vector) and xmm12/xmm13 (scalar)
    vmovapd %xmm0, %xmm12           # alpha scalar
    vmovapd %xmm1, %xmm13           # beta scalar
    vbroadcastsd %xmm0, %ymm14      # alpha broadcast
    vbroadcastsd %xmm1, %ymm15      # beta broadcast

    # save pointers we need later in memory-free registers
    # rsi=A, rdi=n, rdx=u1, rcx=v1, r8=u2, r9=v2, r10=w, r11=x, r14=y, r15=z

#=============================================================
# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#=============================================================
    xor     %rbx, %rbx              # i = 0
    mov     %rsi, %r12              # row pointer = A

.Lp1_i:
    vbroadcastsd (%rdx,%rbx,8), %ymm0       # u1[i]
    vbroadcastsd (%r8,%rbx,8), %ymm1        # u2[i]

    xor     %rax, %rax                      # j = 0
    mov     %rdi, %r13
    and     $-4, %r13                       # n & ~3

    test    %r13, %r13
    jle     .Lp1_j_tail

.Lp1_j4:
    vmovupd (%rcx,%rax,8), %ymm2            # v1[j..j+3]
    vmovupd (%r9,%rax,8), %ymm3             # v2[j..j+3]
    vmovupd (%r12,%rax,8), %ymm4            # A[i][j..j+3]
    vfmadd231pd %ymm0, %ymm2, %ymm4         # += u1[i]*v1[j]
    vfmadd231pd %ymm1, %ymm3, %ymm4         # += u2[i]*v2[j]
    vmovupd %ymm4, (%r12,%rax,8)
    add     $4, %rax
    cmp     %r13, %rax
    jl      .Lp1_j4

.Lp1_j_tail:
    cmp     %rdi, %rax
    jge     .Lp1_j_done
.Lp1_j1:
    vmovsd  (%rcx,%rax,8), %xmm2
    vmovsd  (%r9,%rax,8), %xmm3
    vmovsd  (%r12,%rax,8), %xmm4
    vfmadd231sd %xmm0, %xmm2, %xmm4
    vfmadd231sd %xmm1, %xmm3, %xmm4
    vmovsd  %xmm4, (%r12,%rax,8)
    add     $1, %rax
    cmp     %rdi, %rax
    jl      .Lp1_j1

.Lp1_j_done:
    lea     (%r12,%rdi,8), %r12             # next row
    add     $1, %rbx
    cmp     %rdi, %rbx
    jl      .Lp1_i

#=============================================================
# Phase 2: x[i] += beta * A[j][i] * y[j]   (i.e. x += beta * A^T * y)
# Loop over j (rows of A) outer, i (columns) inner -> vectorizes over i.
#=============================================================
    xor     %rbx, %rbx              # j = 0
    mov     %rsi, %r12              # row pointer = A

.Lp2_j:
    vmovsd  (%r14,%rbx,8), %xmm0            # y[j]
    vmulsd  %xmm13, %xmm0, %xmm0            # beta*y[j]
    vbroadcastsd %xmm0, %ymm0

    xor     %rax, %rax                      # i = 0
    mov     %rdi, %r13
    and     $-4, %r13

    test    %r13, %r13
    jle     .Lp2_i_tail

.Lp2_i4:
    vmovupd (%r12,%rax,8), %ymm1            # A[j][i..i+3]
    vmovupd (%r11,%rax,8), %ymm2            # x[i..i+3]
    vfmadd231pd %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    add     $4, %rax
    cmp     %r13, %rax
    jl      .Lp2_i4

.Lp2_i_tail:
    cmp     %rdi, %rax
    jge     .Lp2_i_done
.Lp2_i1:
    vmovsd  (%r12,%rax,8), %xmm1
    vmovsd  (%r11,%rax,8), %xmm2
    vfmadd231sd %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)
    add     $1, %rax
    cmp     %rdi, %rax
    jl      .Lp2_i1

.Lp2_i_done:
    lea     (%r12,%rdi,8), %r12
    add     $1, %rbx
    cmp     %rdi, %rbx
    jl      .Lp2_j

#=============================================================
# Phase 3: x[i] += z[i]
#=============================================================
    xor     %rax, %rax
    mov     %rdi, %r13
    and     $-4, %r13
    test    %r13, %r13
    jle     .Lp3_tail

.Lp3_4:
    vmovupd (%r11,%rax,8), %ymm0
    vmovupd (%r15,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    add     $4, %rax
    cmp     %r13, %rax
    jl      .Lp3_4

.Lp3_tail:
    cmp     %rdi, %rax
    jge     .Lp3_done
.Lp3_1:
    vmovsd  (%r11,%rax,8), %xmm0
    vaddsd  (%r15,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    add     $1, %rax
    cmp     %rdi, %rax
    jl      .Lp3_1
.Lp3_done:

#=============================================================
# Phase 4: w[i] += alpha * A[i][j] * x[j]   (w += alpha * A * x)
# Dot product per row, vectorized over j.
#=============================================================
    xor     %rbx, %rbx              # i = 0
    mov     %rsi, %r12              # row pointer = A

.Lp4_i:
    vxorpd  %ymm3, %ymm3, %ymm3             # acc vector
    vxorpd  %xmm4, %xmm4, %xmm4             # acc scalar

    xor     %rax, %rax                      # j = 0
    mov     %rdi, %r13
    and     $-4, %r13
    test    %r13, %r13
    jle     .Lp4_j_tail

.Lp4_j4:
    vmovupd (%r12,%rax,8), %ymm1            # A[i][j..j+3]
    vmovupd (%r11,%rax,8), %ymm2            # x[j..j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm3
    add     $4, %rax
    cmp     %r13, %rax
    jl      .Lp4_j4

.Lp4_j_tail:
    cmp     %rdi, %rax
    jge     .Lp4_j_done
.Lp4_j1:
    vmovsd  (%r12,%rax,8), %xmm1
    vmovsd  (%r11,%rax,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm4
    add     $1, %rax
    cmp     %rdi, %rax
    jl      .Lp4_j1

.Lp4_j_done:
    # horizontal sum of ymm3 + xmm4
    vextractf128 $1, %ymm3, %xmm0
    vaddpd  %xmm0, %xmm3, %xmm0             # [a0+a2, a1+a3]
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0             # total dot product

    vmulsd  %xmm12, %xmm0, %xmm0            # alpha * dot
    vaddsd  (%r10,%rbx,8), %xmm0, %xmm0     # + w[i]
    vmovsd  %xmm0, (%r10,%rbx,8)

    lea     (%r12,%rdi,8), %r12
    add     $1, %rbx
    cmp     %rdi, %rbx
    jl      .Lp4_i

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
