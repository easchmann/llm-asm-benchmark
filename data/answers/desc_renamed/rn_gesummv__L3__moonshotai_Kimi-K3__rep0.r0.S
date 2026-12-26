    .text
    .globl  combo_matvec
    .type   combo_matvec, @function

# void combo_matvec(double *out, const double *Q, double b2, long n,
#                   double *work, const double *P, double a1, const double *xv)
#
# System V AMD64 calling convention:
#   rdi = out, rsi = Q, xmm0 = b2, rdx = n, rcx = work,
#   r8  = P,  xmm1 = a1, r9 = xv
#
# Computes: out = a1 * (P * xv) + b2 * (Q * xv)
# P and Q are column-major n x n matrices (column j starts at j*n*8 bytes).
#
# Register use inside:
#   r10 = outer index j / loop index, r11 = inner index i
#   rbx = running column pointer, r12 = n & -4 (vector bound)
#   ymm7 = zero, ymm4 = broadcast xv[j], ymm3 = broadcast a1, ymm2 = broadcast b2

combo_matvec:
    pushq   %rbx
    pushq   %r12

    vxorpd  %ymm7, %ymm7, %ymm7        # constant zero
    movq    %rdx, %r12
    andq    $-4, %r12                  # r12 = n rounded down to a multiple of 4

# ---------------- Phase 1: work = P * xv ----------------
    # zero work[0..n)
    xorq    %r10, %r10
.Lz1v:
    cmpq    %r10, %r12
    jle     .Lz1s
    vmovupd %ymm7, (%rcx,%r10,8)
    addq    $4, %r10
    jmp     .Lz1v
.Lz1s:
    cmpq    %r10, %rdx
    jle     .Lz1done
    vmovsd  %xmm7, (%rcx,%r10,8)
    incq    %r10
    jmp     .Lz1s
.Lz1done:

    movq    %r8, %rbx                  # rbx = &P[0 + j*n]
    xorq    %r10, %r10                 # j = 0
.Lp1j:
    vbroadcastsd (%r9,%r10,8), %ymm4   # all lanes = xv[j]
    xorq    %r11, %r11                 # i = 0
.Lp1v:
    cmpq    %r11, %r12
    jle     .Lp1s
    vmovupd (%rbx,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5        # xv[j] * P[i..i+3, j]
    vaddpd  (%rcx,%r11,8), %ymm5, %ymm6
    vmovupd %ymm6, (%rcx,%r11,8)
    addq    $4, %r11
    jmp     .Lp1v
.Lp1s:
    cmpq    %r11, %rdx
    jle     .Lp1next
    vmovsd  (%rbx,%r11,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  (%rcx,%r11,8), %xmm5, %xmm6
    vmovsd  %xmm6, (%rcx,%r11,8)
    incq    %r11
    jmp     .Lp1s
.Lp1next:
    leaq    (,%rdx,8), %rax
    addq    %rax, %rbx                 # next column of P
    incq    %r10
    cmpq    %r10, %rdx
    jg      .Lp1j

# ---------------- Phase 2: out = Q * xv ----------------
    # zero out[0..n)  (initial contents of out are undefined)
    xorq    %r10, %r10
.Lz2v:
    cmpq    %r10, %r12
    jle     .Lz2s
    vmovupd %ymm7, (%rdi,%r10,8)
    addq    $4, %r10
    jmp     .Lz2v
.Lz2s:
    cmpq    %r10, %rdx
    jle     .Lz2done
    vmovsd  %xmm7, (%rdi,%r10,8)
    incq    %r10
    jmp     .Lz2s
.Lz2done:

    movq    %rsi, %rbx                 # rbx = &Q[0 + j*n]
    xorq    %r10, %r10                 # j = 0
.Lp2j:
    vbroadcastsd (%r9,%r10,8), %ymm4   # all lanes = xv[j]
    xorq    %r11, %r11                 # i = 0
.Lp2v:
    cmpq    %r11, %r12
    jle     .Lp2s
    vmovupd (%rbx,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5        # xv[j] * Q[i..i+3, j]
    vaddpd  (%rdi,%r11,8), %ymm5, %ymm6
    vmovupd %ymm6, (%rdi,%r11,8)
    addq    $4, %r11
    jmp     .Lp2v
.Lp2s:
    cmpq    %r11, %rdx
    jle     .Lp2next
    vmovsd  (%rbx,%r11,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  (%rdi,%r11,8), %xmm5, %xmm6
    vmovsd  %xmm6, (%rdi,%r11,8)
    incq    %r11
    jmp     .Lp2s
.Lp2next:
    leaq    (,%rdx,8), %rax
    addq    %rax, %rbx                 # next column of Q
    incq    %r10
    cmpq    %r10, %rdx
    jg      .Lp2j

# ---------------- Phase 3: out = a1 * work + b2 * out ----------------
    vbroadcastsd %xmm1, %ymm3          # a1
    vbroadcastsd %xmm0, %ymm2          # b2
    xorq    %r10, %r10
.Lcv:
    cmpq    %r10, %r12
    jle     .Lcs
    vmovupd (%rcx,%r10,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4        # a1 * work
    vmovupd (%rdi,%r10,8), %ymm5
    vmulpd  %ymm2, %ymm5, %ymm5        # b2 * out
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi,%r10,8)
    addq    $4, %r10
    jmp     .Lcv
.Lcs:
    cmpq    %r10, %rdx
    jle     .Lret
    vmovsd  (%rcx,%r10,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  (%rdi,%r10,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi,%r10,8)
    incq    %r10
    jmp     .Lcs

.Lret:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size   combo_matvec, .-combo_matvec

    .section .note.GNU-stack,"",@progbits
