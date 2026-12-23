# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# GNU assembler, AT&T syntax, x86-64 System V.
# Uses AVX (256-bit, separate multiply and add, no FMA, no AVX-512).

.section .text
.globl gemver
.type gemver, @function
gemver:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15                        # 6*8 = 48 bytes

    # Stack arguments: w at 8(%rsp), x at 16(%rsp), y at 24(%rsp), z at 32(%rsp) on entry.
    mov     56(%rsp), %r10              # r10 = w
    mov     64(%rsp), %r11              # r11 = x
    mov     72(%rsp), %rbx              # rbx = y
    mov     80(%rsp), %r12              # r12 = z

    mov     %rdi, %rbp
    and     $-4, %rbp                   # rbp = n4 = n & -4 (vector loop limit)
    mov     %rdi, %r15
    shl     $3, %r15                    # r15 = 8*n (row stride of A)

    # xmm0 = alpha, xmm1 = beta (kept throughout, never written)

# ---------------------------------------------------------------------
# Step 1: A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
# ---------------------------------------------------------------------
    xor     %r14d, %r14d                # r14 = i
    mov     %rsi, %r13                  # r13 = current row of A
.Lrow1:
    vbroadcastsd (%rdx,%r14,8), %ymm2   # ymm2 = u1[i]
    vbroadcastsd (%r8,%r14,8), %ymm3    # ymm3 = u2[i]
    xor     %eax, %eax                  # rax = j
.Lvec1:
    cmp     %rbp, %rax
    jae     .Ltail1
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm4 # ymm4 = u1[i]*v1[j..j+3]
    vmulpd  (%r9,%rax,8), %ymm3, %ymm5  # ymm5 = u2[i]*v2[j..j+3]
    vmovupd (%r13,%rax,8), %ymm6        # ymm6 = A[i][j..j+3]
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r13,%rax,8)
    add     $4, %rax
    jmp     .Lvec1
.Ltail1:
    cmp     %rdi, %rax
    jae     .Lrowend1
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm4 # u1[i]*v1[j]
    vmulsd  (%r9,%rax,8), %xmm3, %ymm5  # u2[i]*v2[j] (also fills xmm5 = ymm5 low)
    vaddsd  (%r13,%rax,8), %xmm4, %xmm4 # + A[i][j]
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rax,8)
    inc     %rax
    jmp     .Ltail1
.Lrowend1:
    add     %r15, %r13                  # next row
    inc     %r14
    cmp     %rdi, %r14
    jb      .Lrow1

# ---------------------------------------------------------------------
# Step 2: x[c] += beta * sum_r A[r][c] * y[r]
#         (row-wise: for each r, x[c] += (beta*y[r]) * A[r][c])
# ---------------------------------------------------------------------
    mov     %rsi, %r13
    xor     %r14d, %r14d                # r14 = r
.Lrow2:
    vmovsd  (%rbx,%r14,8), %xmm2        # y[r]
    vmulsd  %xmm1, %xmm2, %xmm2         # beta * y[r]
    vbroadcastsd %xmm2, %ymm2
    xor     %eax, %eax                  # rax = c
.Lvec2:
    cmp     %rbp, %rax
    jae     .Ltail2
    vmovupd (%r11,%rax,8), %ymm3        # x[c..c+3]
    vmulpd  (%r13,%rax,8), %ymm2, %ymm4 # t * A[r][c..c+3]
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rax,8)
    add     $4, %rax
    jmp     .Lvec2
.Ltail2:
    cmp     %rdi, %rax
    jae     .Lrowend2
    vmulsd  (%r13,%rax,8), %xmm2, %xmm4 # t * A[r][c]
    vaddsd  (%r11,%rax,8), %xmm4, %xmm4 # + x[c]
    vmovsd  %xmm4, (%r11,%rax,8)
    inc     %rax
    jmp     .Ltail2
.Lrowend2:
    add     %r15, %r13
    inc     %r14
    cmp     %rdi, %r14
    jb      .Lrow2

# ---------------------------------------------------------------------
# Step 3: x[c] += z[c]
# ---------------------------------------------------------------------
    xor     %eax, %eax
.Lvec3:
    cmp     %rbp, %rax
    jae     .Ltail3
    vmovupd (%r11,%rax,8), %ymm3
    vmovupd (%r12,%rax,8), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rax,8)
    add     $4, %rax
    jmp     .Lvec3
.Ltail3:
    cmp     %rdi, %rax
    jae     .Lstep4
    vmovsd  (%r11,%rax,8), %xmm3
    vaddsd  (%r12,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r11,%rax,8)
    inc     %rax
    jmp     .Ltail3

# ---------------------------------------------------------------------
# Step 4: w[i] += alpha * (A row i . x)
# ---------------------------------------------------------------------
.Lstep4:
    mov     %rsi, %r13
    xor     %r14d, %r14d                # r14 = i
.Lrow4:
    vxorpd  %ymm2, %ymm2, %ymm2         # vector accumulator (4 lanes)
    xor     %eax, %eax                  # rax = j
.Lvec4:
    cmp     %rbp, %rax
    jae     .Laftervec4
    vmovupd (%r13,%rax,8), %ymm3        # ymm3 = A[i][j..j+3]
    vmulpd  (%r11,%rax,8), %ymm3, %ymm3 # * x[j..j+3]
    vaddpd  %ymm3, %ymm2, %ymm2
    add     $4, %rax
    jmp     .Lvec4
.Laftervec4:
    # Reduce the 4-lane accumulator to a scalar.
    # Note: vhaddpd on ymm works per 128-bit lane, so split lanes first.
    vextractf128 $1, %ymm2, %xmm5       # xmm5 = [a2, a3]
    vhaddpd %xmm2, %xmm2, %xmm2         # xmm2 = [a0+a1, a0+a1]
    vhaddpd %xmm5, %xmm5, %xmm5         # xmm5 = [a2+a3, a2+a3]
    vxorpd  %xmm3, %xmm3, %xmm3         # scalar tail accumulator
.Ltail4:
    cmp     %rdi, %rax
    jae     .Lred4
    vmovsd  (%r13,%rax,8), %xmm4        # A[i][j]
    vmulsd  (%r11,%rax,8), %xmm4, %xmm4 # * x[j]
    vaddsd  %xmm4, %xmm3, %xmm3
    inc     %rax
    jmp     .Ltail4
.Lred4:
    vaddsd  %xmm2, %xmm3, %xmm3         # + (a0+a1)
    vaddsd  %xmm5, %xmm3, %xmm3         # + (a2+a3)  -> full dot product
    vmulsd  %xmm0, %xmm3, %xmm3         # alpha * dot
    vmovsd  (%r10,%r14,8), %xmm4        # w[i]
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r10,%r14,8)
    add     %r15, %r13
    inc     %r14
    cmp     %rdi, %r14
    jb      .Lrow4

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
.size gemver, .-gemver
