# ---------------------------------------------------------------------------
# gemver -- x86-64 (GNU assembler, AT&T syntax), System V AMD64 ABI
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
#   n  -> %rdi        alpha -> %xmm0     beta -> %xmm1
#   A  -> %rsi        u1 -> %rdx         v1 -> %rcx
#   u2 -> %r8         v2 -> %r9
#   w  -> 16(%rbp)    x -> 24(%rbp)      y -> 32(%rbp)    z -> 40(%rbp)
#
# Steps performed (A row-major, A[i][j] = A[i*n + j]):
#   1) A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#   2) x[i]    += beta * sum_j A[j][i]*y[j]        (updated A)
#   3) x[i]    += z[i]
#   4) w[i]    += alpha * sum_j A[i][j]*x[j]       (updated A and updated x)
#
# Vector width: 4 doubles (256-bit AVX, unaligned-safe, no FMA, no AVX-512).
# ---------------------------------------------------------------------------

    .text
    .globl gemver
    .type  gemver, @function
    .p2align 4
gemver:
    endbr64
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $24, %rsp                     # local slots for alpha/beta

    vmovsd %xmm0, -64(%rbp)            # save alpha
    vmovsd %xmm1, -56(%rbp)            # save beta

    mov  %rdi, %r15                    # r15 = n              (kept)
    mov  %rdi, %r13
    shl  $3, %r13                      # r13 = 8*n row stride (kept)
    mov  %rdi, %r12
    and  $-4, %r12                     # r12 = n & ~3  (full-vector count)

# ------------------- Step 1: A += u1*v1^T + u2*v2^T --------------------
    mov  %rsi, %r10                    # r10 = current A row
    xor  %ebx, %ebx                    # i = 0
.Lp1_row:
    vbroadcastsd (%rdx,%rbx,8), %ymm0  # ymm0 = u1[i]
    vbroadcastsd (%r8,%rbx,8),  %ymm1  # ymm1 = u2[i]
    xor  %r11d, %r11d                  # j = 0
    jmp  .Lp1_vchk
.Lp1_v:
    vmulpd (%rcx,%r11,8), %ymm0, %ymm2 # u1[i]*v1[j..j+3]
    vmulpd (%r9,%r11,8),  %ymm1, %ymm3 # u2[i]*v2[j..j+3]
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd (%r10,%r11,8), %ymm2, %ymm2 # + A[i][j..j+3]
    vmovupd %ymm2, (%r10,%r11,8)
    add  $4, %r11
.Lp1_vchk:
    cmp  %r12, %r11
    jb   .Lp1_v
    mov  %r12, %rax                    # scalar remainder: j = n&~3 .. n-1
    cmp  %r15, %rax
    jae  .Lp1_next
.Lp1_t:
    vmovsd (%rcx,%rax,8), %xmm2        # v1[j]
    vmulsd %xmm0, %xmm2, %xmm2         # * u1[i]
    vmovsd (%r9,%rax,8),  %xmm3        # v2[j]
    vmulsd %xmm1, %xmm3, %xmm3         # * u2[i]
    vaddsd %xmm3, %xmm2, %xmm2
    vaddsd (%r10,%rax,8), %xmm2, %xmm2 # + A[i][j]
    vmovsd %xmm2, (%r10,%rax,8)
    inc  %rax
    cmp  %r15, %rax
    jb   .Lp1_t
.Lp1_next:
    add  %r13, %r10                    # advance to next row
    inc  %rbx
    cmp  %r15, %rbx
    jb   .Lp1_row

# --------------- Steps 2+3: x += beta * A^T y ;  x += z ----------------
    mov  32(%rbp), %r14                # r14 = y
    mov  24(%rbp), %r11                # r11 = x (block pointer)
    vbroadcastsd -56(%rbp), %ymm0      # ymm0 = beta
    xor  %ebx, %ebx                    # i0 = first column of current block
.Lp2_chkblk:
    lea  4(%rbx), %rax
    cmp  %r15, %rax
    ja   .Lp2_tail
.Lp2_blk:                              # process columns i0..i0+3
    vxorpd %ymm2, %ymm2, %ymm2         # ymm2 = 4 accumulators (one per column)
    lea  (%rsi,%rbx,8), %rdx           # rdx = &A[0][i0]
    xor  %eax, %eax                    # j = 0
.Lp2_rchk:
    cmp  %r15, %rax
    jae  .Lp2_bend
.Lp2_r:
    vbroadcastsd (%r14,%rax,8), %ymm1  # ymm1 = y[j]
    vmulpd (%rdx), %ymm1, %ymm3        # A[j][i0..i0+3] * y[j]
    vaddpd %ymm3, %ymm2, %ymm2
    add  %r13, %rdx
    inc  %rax
    jmp  .Lp2_rchk
.Lp2_bend:
    vmulpd %ymm0, %ymm2, %ymm2         # * beta
    vmovupd (%r11), %ymm3              # x[i0..i0+3]
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11)
    add  $32, %r11
    add  $4, %rbx
    jmp  .Lp2_chkblk
.Lp2_tail:                             # remaining (n & 3) columns, scalar
    cmp  %r15, %rbx
    jae  .Lp2_addz
    vxorpd %xmm2, %xmm2, %xmm2         # s = 0
    lea  (%rsi,%rbx,8), %rdx           # rdx = &A[0][i]
    xor  %eax, %eax                    # j = 0
.Lp2_trchk:
    cmp  %r15, %rax
    jae  .Lp2_tst
.Lp2_tr:
    vmovsd (%rdx), %xmm3               # A[j][i]
    vmulsd (%r14,%rax,8), %xmm3, %xmm3 # * y[j]
    vaddsd %xmm3, %xmm2, %xmm2
    add  %r13, %rdx
    inc  %rax
    jmp  .Lp2_trchk
.Lp2_tst:
    vmulsd %xmm0, %xmm2, %xmm2         # * beta   (xmm0 low lane = beta)
    vaddsd (%r11), %xmm2, %xmm2        # + x[i]
    vmovsd %xmm2, (%r11)
    add  $8, %r11
    inc  %rbx
    jmp  .Lp2_tail

.Lp2_addz:                             # x[i] += z[i]
    mov  24(%rbp), %r11
    mov  40(%rbp), %rdx
    mov  %r15, %rcx
    and  $-4, %rcx
    xor  %eax, %eax
    jmp  .Lp2_zvchk
.Lp2_zv:
    vmovupd (%r11,%rax,8), %ymm0
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    add  $4, %rax
.Lp2_zvchk:
    cmp  %rcx, %rax
    jb   .Lp2_zv
.Lp2_zt:
    cmp  %r15, %rax
    jae  .Lp2_done
    vmovsd (%r11,%rax,8), %xmm0
    vaddsd (%rdx,%rax,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r11,%rax,8)
    inc  %rax
    jmp  .Lp2_zt
.Lp2_done:

# --------------- Step 4: w += alpha * (A x)  (updated A, x) ------------
    mov  16(%rbp), %r14                # r14 = w
    mov  24(%rbp), %r11                # r11 = x
    vbroadcastsd -64(%rbp), %ymm0      # ymm0 = alpha
    mov  %rsi, %rdx                    # rdx = &A[i][0]
    xor  %ebx, %ebx                    # i = 0
.Lp3_row:
    vxorpd %ymm1, %ymm1, %ymm1         # ymm1 = 4-lane dot accumulator
    mov  %r15, %rcx
    and  $-4, %rcx
    xor  %eax, %eax                    # j = 0
    jmp  .Lp3_vchk
.Lp3_v:
    vmovupd (%rdx,%rax,8), %ymm2       # A[i][j..j+3]
    vmulpd  (%r11,%rax,8), %ymm2, %ymm2# * x[j..j+3]
    vaddpd  %ymm2, %ymm1, %ymm1
    add  $4, %rax
.Lp3_vchk:
    cmp  %rcx, %rax
    jb   .Lp3_v
    vxorpd %xmm4, %xmm4, %xmm4         # scalar-remainder accumulator
.Lp3_tchk:
    cmp  %r15, %rax
    jae  .Lp3_red
.Lp3_t:
    vmovsd (%rdx,%rax,8), %xmm3        # A[i][j]
    vmulsd (%r11,%rax,8), %xmm3, %xmm3 # * x[j]
    vaddsd %xmm3, %xmm4, %xmm4
    inc  %rax
    jmp  .Lp3_tchk
.Lp3_red:
    vextractf128 $1, %ymm1, %xmm2      # horizontal reduce of 4 lanes
    vaddpd %xmm2, %xmm1, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vaddsd %xmm4, %xmm2, %xmm2         # include scalar remainder
    vmulsd %xmm0, %xmm2, %xmm2         # * alpha (xmm0 low lane = alpha)
    vaddsd (%r14), %xmm2, %xmm2        # + w[i]
    vmovsd %xmm2, (%r14)
    add  $8, %r14
    add  %r13, %rdx                    # next A row
    inc  %rbx
.Lp3_rchk:
    cmp  %r15, %rbx
    jb   .Lp3_row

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

    .section .note.GNU-stack,"",@progbits
