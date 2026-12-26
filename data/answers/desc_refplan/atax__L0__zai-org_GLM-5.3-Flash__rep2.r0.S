# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
# AT&T syntax, System V AMD64 ABI, GNU assembler.
# Uses AVX (256-bit) only; no FMA, no AVX-512, no legacy SSE encodings.
#
# Register usage:
#   rdi = m, then row counter (counts down)
#   rsi = n (held throughout)
#   rdx = pointer to current row of A, advances by 8*n bytes per row
#   rcx = x
#   r8  = y
#   r9  = pointer to tmp[i], advances by 8 bytes per row
#   r10 = column index j
#   r11 = n rounded down to a multiple of 4 (end of vector part)
#   rax = 8*n (row stride in bytes)
#   ymm0 = zeros (for clearing y)
#   ymm1 = dot-product accumulator / scalar s
#   ymm2, ymm3 = temporaries
#   ymm4 = broadcast of tmp[i]

    .text
    .globl atax
    .type atax, @function
atax:
    # rdi=m rsi=n rdx=A rcx=x r8=y r9=tmp
    movq    %rsi, %r11
    andq    $-4, %r11              # r11 = n & -4
    movq    %rsi, %rax
    shlq    $3, %rax               # rax = 8*n (row stride in bytes)

    # ---- 1. Clear y (initial contents undefined) ----
    xorl    %r10d, %r10d           # j = 0
    vxorps  %ymm0, %ymm0, %ymm0
.Lclr_vec:
    cmpq    %r11, %r10
    jae     .Lclr_vec_end
    vmovupd %ymm0, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lclr_vec
.Lclr_vec_end:
    vxorps  %xmm0, %xmm0, %xmm0
.Lclr_sca:
    cmpq    %rsi, %r10
    jge     .Lclr_done
    vmovsd  %xmm0, (%r8,%r10,8)
    incq    %r10
    jmp     .Lclr_sca
.Lclr_done:

    # ---- 2. Main loop over rows ----
.Lrow:
    # a) tmp[i] = sum_j A[i][j] * x[j]   (dot product)
    vxorps  %ymm1, %ymm1, %ymm1
    xorl    %r10d, %r10d
.Ldot_vec:
    cmpq    %r11, %r10
    jae     .Ldot_vec_end
    vmovupd (%rdx,%r10,8), %ymm2
    vmovupd (%rcx,%r10,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %r10
    jmp     .Ldot_vec
.Ldot_vec_end:
    # reduce four lanes to one scalar
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1     # lane 0 = full sum
.Ldot_sca:
    cmpq    %rsi, %r10
    jge     .Ldot_done
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  (%rcx,%r10,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %r10
    jmp     .Ldot_sca
.Ldot_done:
    vmovsd  %xmm1, (%r9)            # tmp[i] = s

    # c) y[j] += A[i][j] * s
    vbroadcastsd (%r9), %ymm4
    xorl    %r10d, %r10d
.Lup_vec:
    cmpq    %r11, %r10
    jae     .Lup_vec_end
    vmovupd (%rdx,%r10,8), %ymm2
    vmulpd  %ymm4, %ymm2, %ymm2
    vmovupd (%r8,%r10,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lup_vec
.Lup_vec_end:
.Lup_sca:
    cmpq    %rsi, %r10
    jge     .Lup_done
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  %xmm4, %xmm2, %xmm2     # A[i][j] * s (lane 0 of ymm4 = s)
    vmovsd  (%r8,%r10,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%r10,8)
    incq    %r10
    jmp     .Lup_sca
.Lup_done:
    addq    %rax, %rdx              # advance to next row of A
    addq    $8, %r9                 # next tmp element
    decq    %rdi
    jnz     .Lrow

    vzeroupper
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
