# gemver - Polybench-style kernel, x86-64 GNU assembler (AT&T syntax)
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V AMD64 calling convention:
#   n    -> rdi          alpha -> xmm0
#   beta -> xmm1         A     -> rsi
#   u1   -> rdx          v1    -> rcx
#   u2   -> r8           v2    -> r9
#   w    -> 16(%rbp)     x     -> 24(%rbp)   (after push %rbp)
#   y    -> 32(%rbp)     z     -> 40(%rbp)

    .text
    .globl gemver
    .type gemver, @function
gemver:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $24, %rsp                    # alpha at (%rsp), beta at 8(%rsp)

    vmovsd %xmm0, (%rsp)              # save alpha
    vmovsd %xmm1, 8(%rsp)             # save beta

    mov  %rdi, %r15                   # r15 = n
    mov  %rsi, %rdi                   # rdi = A
    mov  %rdx, %rsi                   # rsi = u1
    mov  %rcx, %rdx                   # rdx = v1
    mov  %r8,  %rcx                   # rcx = u2
    mov  %r9,  %r8                    # r8  = v2

    mov  %rdi, %rbx                   # rbx = A row pointer
    xor  %r11, %r11                   # r11 = i

    # ---------------- Part 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ----------------
.Lp1_i:
    vbroadcastsd (%rsi, %r11, 8), %ymm14   # u1[i]
    vbroadcastsd (%rcx, %r11, 8), %ymm15   # u2[i]
    mov  %rdx, %r10                        # v1 pointer
    mov  %r8,  %r9                         # v2 pointer
    mov  %r15, %r13                        # remaining count
.Lp1_v:
    cmp  $4, %r13
    jl   .Lp1_t
    vmovupd (%rbx), %ymm0                  # A[i][j..j+3]
    vmulpd (%r10), %ymm14, %ymm1           # u1[i]*v1[j..]
    vaddpd %ymm0, %ymm1, %ymm1             # A + u1*v1
    vmulpd (%r9), %ymm15, %ymm2            # u2[i]*v2[j..]
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rbx)
    add  $32, %rbx
    add  $32, %r10
    add  $32, %r9
    sub  $4, %r13
    jmp  .Lp1_v
.Lp1_t:
    test %r13, %r13
    je   .Lp1_n
.Lp1_s:
    vmovsd (%rbx), %xmm3                   # A[i][j]
    vmulsd (%r10), %xmm14, %xmm4           # u1[i]*v1[j]
    vaddsd %xmm3, %xmm4, %xmm4
    vmulsd (%r9), %xmm15, %xmm5            # u2[i]*v2[j]
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%rbx)
    add  $8, %rbx
    add  $8, %r10
    add  $8, %r9
    dec  %r13
    jne  .Lp1_s
.Lp1_n:
    # rbx has already advanced past exactly one full row (n doubles),
    # so it now points at the start of the next row. Do NOT advance again.
    inc  %r11
    cmp  %r15, %r11
    jl   .Lp1_i

    # ---------------- Part 2 (reordered over j): x[i] += beta*A[j][i]*y[j] --------
    mov  24(%rbp), %rbx                    # x
    mov  %rbx, %rcx                        # keep x base for part 4
    mov  32(%rbp), %r11                    # y
    vbroadcastsd 8(%rsp), %ymm2            # beta
    xor  %r12, %r12                        # j
    xor  %r13, %r13                        # j*n (elements)
.Lp2_j:
    vbroadcastsd (%r11, %r12, 8), %ymm0    # y[j]
    lea  (%rdi, %r13, 8), %r8              # A row j (column of interest)
    mov  %rbx, %r9                         # x pointer
    mov  %r15, %r14                        # i count
.Lp2_v:
    cmp  $4, %r14
    jl   .Lp2_t
    vmulpd (%r8), %ymm2, %ymm1             # beta*A[j][i..i+3]
    vmulpd %ymm0, %ymm1, %ymm1             # * y[j]
    vaddpd (%r9), %ymm1, %ymm1             # + x[i..i+3]
    vmovupd %ymm1, (%r9)
    add  $32, %r8
    add  $32, %r9
    sub  $4, %r14
    jmp  .Lp2_v
.Lp2_t:
    test %r14, %r14
    je   .Lp2_n
.Lp2_s:
    vmulsd (%r8), %xmm2, %xmm1             # beta*A[j][i]
    vmulsd %xmm0, %xmm1, %xmm1             # * y[j]
    vaddsd (%r9), %xmm1, %xmm1             # + x[i]
    vmovsd %xmm1, (%r9)
    add  $8, %r8
    add  $8, %r9
    dec  %r14
    jne  .Lp2_s
.Lp2_n:
    add  %r15, %r13
    inc  %r12
    cmp  %r15, %r12
    jl   .Lp2_j

    # ---------------- Part 3: x[i] += z[i] ----------------------------------------
    mov  40(%rbp), %r11                    # z
    mov  %rbx, %r9                         # x pointer
    mov  %r15, %r14
.Lp3_v:
    cmp  $4, %r14
    jl   .Lp3_t
    vmovupd (%r9), %ymm0
    vaddpd (%r11), %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    add  $32, %r9
    add  $32, %r11
    sub  $4, %r14
    jmp  .Lp3_v
.Lp3_t:
    test %r14, %r14
    je   .Lp3_n
.Lp3_s:
    vmovsd (%r9), %xmm0
    vaddsd (%r11), %xmm0, %xmm0
    vmovsd %xmm0, (%r9)
    add  $8, %r9
    add  $8, %r11
    dec  %r14
    jne  .Lp3_s
.Lp3_n:

    # ---------------- Part 4: w[i] += alpha * sum_j A[i][j]*x[j] -------------------
    vbroadcastsd (%rsp), %ymm15            # alpha
    mov  16(%rbp), %r11                    # w
    xor  %r14, %r14                        # i*n (elements)
    xor  %r12, %r12                        # i
.Lp4_i:
    lea  (%rdi, %r14, 8), %r8              # A row i
    mov  %rcx, %r9                         # x pointer
    mov  %r15, %r13                        # j count
    vxorpd %ymm0, %ymm0, %ymm0             # vector partial sums
    vxorpd %xmm3, %xmm3, %xmm3             # scalar tail sums
.Lp4_v:
    cmp  $4, %r13
    jl   .Lp4_t
    vmovupd (%r8), %ymm1                   # A[i][j..j+3]
    vmulpd %ymm15, %ymm1, %ymm1            # alpha*A
    vmulpd (%r9), %ymm1, %ymm1             # * x[j..]
    vaddpd %ymm1, %ymm0, %ymm0
    add  $32, %r8
    add  $32, %r9
    sub  $4, %r13
    jmp  .Lp4_v
.Lp4_t:
    test %r13, %r13
    je   .Lp4_u
.Lp4_s:
    vmulsd (%r8), %xmm15, %xmm1            # alpha*A[i][j]
    vmulsd (%r9), %xmm1, %xmm1             # * x[j]
    vaddsd %xmm1, %xmm3, %xmm3
    add  $8, %r8
    add  $8, %r9
    dec  %r13
    jne  .Lp4_s
.Lp4_u:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0             # pair lanes
    vhaddpd %xmm0, %xmm0, %xmm0            # total sum in low lane
    vaddsd %xmm3, %xmm0, %xmm0             # add scalar-tail sum
    vaddsd (%r11), %xmm0, %xmm0            # + w[i]
    vmovsd %xmm0, (%r11)
    add  $8, %r11
    add  %r15, %r14
    inc  %r12
    cmp  %r15, %r12
    jl   .Lp4_i

    vzeroupper
    add  $24, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
    .size gemver, .-gemver
