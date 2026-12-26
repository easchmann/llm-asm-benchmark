# void trmv(long n, const double *L, const double *x, double *y)
#
# Computes y[i] = sum_{j=0..i} L[i*n + j] * x[j], using only the lower
# triangle (j <= i) of the row-major matrix L.
#
# System V AMD64 calling convention:
#   rdi = n, rsi = L, rdx = x, rcx = y
#
# Register usage:
#   r8  : row index i
#   r9  : remaining element count in the current dot product
#   r10 : pointer into the current row of L
#   r11 : pointer into x
#   rax : scratch for address math
#   ymm0 : accumulator (4 lanes); xmm0 = low partial, xmm2 = saved high partial
#   ymm1 / xmm1 : temporaries

    .text
    .globl trmv
    .type  trmv, @function
trmv:
    xor     %r8d, %r8d                  # i = 0

.Louter:
    # r10 = L + i*n (row start, bytes: i*n*8)
    mov     %r8, %rax
    imul    %rdi, %rax
    shl     $3, %rax
    lea     (%rsi,%rax,1), %r10

    mov     %rdx, %r11                  # r11 = x
    lea     1(%r8), %r9                 # element count for this row: i+1

    vxorpd  %ymm0, %ymm0, %ymm0        # accumulator = 0

    # ---- main loop: 4 doubles per iteration (AVX) ----
.Lvec4:
    cmp     $4, %r9
    jb      .Lsavehigh
    vmovupd (%r10), %ymm1
    vmulpd  (%r11), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $32, %r10
    add     $32, %r11
    sub     $4, %r9
    ja      .Lvec4

.Lsavehigh:
    # Save the high-lane partial sum now: the 128-bit VEX tail ops below
    # zero the upper half of ymm0, so the high partial must be moved aside.
    vextractf128 $1, %ymm0, %xmm2

    # ---- tail: 2 doubles per iteration ----
.Ltail2:
    cmp     $2, %r9
    jb      .Lscalar
    vmovupd (%r10), %xmm1
    vmulpd  (%r11), %xmm1, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    add     $16, %r10
    add     $16, %r11
    sub     $2, %r9

    # ---- tail: single doubles ----
.Lscalar:
    test    %r9, %r9
    jz      .Lhsum
.Lscloop:
    vmovsd  (%r10), %xmm1
    vmulsd  (%r11), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %r10
    add     $8, %r11
    dec     %r9
    jnz     .Lscloop

.Lhsum:
    # Combine all four partial sums:
    #   xmm0 = [s0, s1] (low-lane accumulation + tails)
    #   xmm2 = [s2, s3] (high-lane accumulation from the AVX loop)
    vaddpd  %xmm2, %xmm0, %xmm0        # [s0+s2, s1+s3]
    vhaddpd %xmm0, %xmm0, %xmm0        # lane 0 = s0+s1+s2+s3 = full sum

    # ---- store y[i] ----
    mov     %r8, %rax
    shl     $3, %rax
    vmovsd  %xmm0, (%rcx,%rax,1)

    inc     %r8
    cmp     %rdi, %r8
    jb      .Louter

    vzeroupper
    ret

    .size trmv, .-trmv
