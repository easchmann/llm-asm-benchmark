    .text
    .p2align 4
    .globl  atax
    .type   atax, @function

# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
# r10 = j, r11 = n & -4 (bound of the 4-wide vector part)
atax:
    movq    %rsi, %r11
    andq    $-4, %r11               # r11 = n rounded down to multiple of 4

    # y[j] = 0 for all j
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r10d, %r10d
.Lclear_vec:
    cmpq    %r11, %r10
    jge     .Lclear_tail
    vmovupd %ymm0, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lclear_vec
.Lclear_tail:
    cmpq    %rsi, %r10
    jge     .Lclear_done
    vmovsd  %xmm0, (%r8,%r10,8)
    addq    $1, %r10
    jmp     .Lclear_tail
.Lclear_done:

    # row loop: rdi counts rows, rdx = current row of A, r9 = &tmp[i]
.Lrow:
    # s = sum_j A[i][j] * x[j]
    vxorpd  %ymm1, %ymm1, %ymm1     # 4 partial sums
    xorl    %r10d, %r10d
.Ldot_vec:
    cmpq    %r11, %r10
    jge     .Ldot_hsum
    vmovupd (%rdx,%r10,8), %ymm2
    vmulpd  (%rcx,%r10,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %r10
    jmp     .Ldot_vec
.Ldot_hsum:
    vextractf128 $1, %ymm1, %xmm2   # fold upper 128 bits into lower
    vaddpd  %xmm2, %xmm1, %xmm1
    vpermilpd $1, %xmm1, %xmm2      # fold lane 1 into lane 0
    vaddsd  %xmm2, %xmm1, %xmm1
.Ldot_tail:                         # remaining n mod 4 columns
    cmpq    %rsi, %r10
    jge     .Ldot_done
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  (%rcx,%r10,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    $1, %r10
    jmp     .Ldot_tail
.Ldot_done:
    vmovsd  %xmm1, (%r9)            # tmp[i] = s
    vbroadcastsd (%r9), %ymm3       # all 4 lanes = s (xmm3 lane 0 = s too)

    # y[j] += A[i][j] * s
    xorl    %r10d, %r10d
.Lupd_vec:
    cmpq    %r11, %r10
    jge     .Lupd_tail
    vmovupd (%rdx,%r10,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  (%r8,%r10,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lupd_vec
.Lupd_tail:
    cmpq    %rsi, %r10
    jge     .Lnext_row
    vmovsd  (%rdx,%r10,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%r8,%r10,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%r10,8)
    addq    $1, %r10
    jmp     .Lupd_tail
.Lnext_row:
    leaq    (%rdx,%rsi,8), %rdx     # next row of A
    addq    $8, %r9                 # next tmp[i]
    decq    %rdi
    jnz     .Lrow

    vzeroupper
    ret

    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
