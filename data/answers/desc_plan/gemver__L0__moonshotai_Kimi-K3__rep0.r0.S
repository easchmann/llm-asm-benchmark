    .text
    .globl  gemver
    .type   gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# SysV args: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1,
#            r8=u2, r9=v2, w/x/y/z on stack.
# After prologue: w=16(%rbp), x=24(%rbp), y=32(%rbp), z=40(%rbp).

gemver:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx

    mov     %rdi, %rax
    and     $-4, %rax               # L = n & ~3: 4-wide vector limit

    vbroadcastsd %xmm1, %ymm14      # ymm14 = {beta,beta,beta,beta}
    vbroadcastsd %xmm0, %ymm15      # ymm15 = {alpha,alpha,alpha,alpha}

# ================= Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] =================
    xor     %r10d, %r10d            # i = 0
.Lp1_outer:
    cmp     %rdi, %r10
    jge     .Lp1_done
    mov     %r10, %rbx
    imul    %rdi, %rbx
    lea     (%rsi,%rbx,8), %rbx     # rbx = &A[i*n]
    vbroadcastsd (%rdx,%r10,8), %ymm4   # ymm4 = u1[i]
    vbroadcastsd (%r8,%r10,8), %ymm5    # ymm5 = u2[i]
    xor     %r11d, %r11d            # j = 0
.Lp1_vec:
    cmp     %rax, %r11
    jge     .Lp1_tail
    vmovupd (%rbx,%r11,8), %ymm0    # A[i][j..j+3]
    vmovupd (%rcx,%r11,8), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1     # u1[i]*v1[j..j+3]
    vmovupd (%r9,%r11,8), %ymm2
    vmulpd  %ymm5, %ymm2, %ymm2     # u2[i]*v2[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%r11,8)
    add     $4, %r11
    jmp     .Lp1_vec
.Lp1_tail:
    cmp     %rdi, %r11
    jge     .Lp1_rowend
    vmovsd  (%rbx,%r11,8), %xmm0
    vmovsd  (%rcx,%r11,8), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1
    vmovsd  (%r9,%r11,8), %xmm2
    vmulsd  %xmm5, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%r11,8)
    inc     %r11
    jmp     .Lp1_tail
.Lp1_rowend:
    inc     %r10
    jmp     .Lp1_outer
.Lp1_done:

# ================= Phase 2: x[i] += beta * A[j][i] * y[j] =================
    mov     24(%rbp), %r8           # r8 = x
    mov     32(%rbp), %r9           # r9 = y
    xor     %r10d, %r10d            # j = 0
.Lp2_outer:
    cmp     %rdi, %r10
    jge     .Lp2_done
    mov     %r10, %rbx
    imul    %rdi, %rbx
    lea     (%rsi,%rbx,8), %rbx     # rbx = &A[j*n]
    vbroadcastsd (%r9,%r10,8), %ymm5    # ymm5 = y[j]
    xor     %r11d, %r11d            # i = 0
.Lp2_vec:
    cmp     %rax, %r11
    jge     .Lp2_tail
    vmovupd (%rbx,%r11,8), %ymm0    # A[j][i..i+3]
    vmulpd  %ymm14, %ymm0, %ymm0    # beta*A
    vmulpd  %ymm5, %ymm0, %ymm0     # (beta*A)*y[j]
    vmovupd (%r8,%r11,8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%r11,8)
    add     $4, %r11
    jmp     .Lp2_vec
.Lp2_tail:
    cmp     %rdi, %r11
    jge     .Lp2_rowend
    vmovsd  (%rbx,%r11,8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  (%r8,%r11,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%r11,8)
    inc     %r11
    jmp     .Lp2_tail
.Lp2_rowend:
    inc     %r10
    jmp     .Lp2_outer
.Lp2_done:

# ================= Phase 3: x[i] += z[i] =================
    mov     40(%rbp), %r9           # r9 = z
    xor     %r10d, %r10d            # i = 0
.Lp3_vec:
    cmp     %rax, %r10
    jge     .Lp3_tail
    vmovupd (%r8,%r10,8), %ymm0
    vmovupd (%r9,%r10,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%r10,8)
    add     $4, %r10
    jmp     .Lp3_vec
.Lp3_tail:
    cmp     %rdi, %r10
    jge     .Lp3_done
    vmovsd  (%r8,%r10,8), %xmm0
    vmovsd  (%r9,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%r10,8)
    inc     %r10
    jmp     .Lp3_tail
.Lp3_done:

# ================= Phase 4: w[i] += alpha * A[i][j] * x[j] =================
    mov     16(%rbp), %r9           # r9 = w
    xor     %r10d, %r10d            # i = 0
.Lp4_outer:
    cmp     %rdi, %r10
    jge     .Lp4_done
    mov     %r10, %rbx
    imul    %rdi, %rbx
    lea     (%rsi,%rbx,8), %rbx     # rbx = &A[i*n]
    vxorpd  %ymm2, %ymm2, %ymm2     # dot-product accumulator
    xor     %r11d, %r11d            # j = 0
.Lp4_vec:
    cmp     %rax, %r11
    jge     .Lp4_hsum
    vmovupd (%rbx,%r11,8), %ymm0    # A[i][j..j+3]
    vmulpd  %ymm15, %ymm0, %ymm0    # alpha*A
    vmovupd (%r8,%r11,8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0     # (alpha*A)*x[j]
    vaddpd  %ymm0, %ymm2, %ymm2
    add     $4, %r11
    jmp     .Lp4_vec
.Lp4_hsum:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2     # lanes: {y0+y2, y1+y3}
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2     # xmm2[0] = y0+y1+y2+y3
.Lp4_tail:
    cmp     %rdi, %r11
    jge     .Lp4_w
    vmovsd  (%rbx,%r11,8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0    # alpha*A
    vmovsd  (%r8,%r11,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0     # (alpha*A)*x[j]
    vaddsd  %xmm0, %xmm2, %xmm2
    inc     %r11
    jmp     .Lp4_tail
.Lp4_w:
    vmovsd  (%r9,%r10,8), %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9,%r10,8)
    inc     %r10
    jmp     .Lp4_outer
.Lp4_done:

    vzeroupper
    pop     %rbx
    pop     %rbp
    ret
    .size   gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
