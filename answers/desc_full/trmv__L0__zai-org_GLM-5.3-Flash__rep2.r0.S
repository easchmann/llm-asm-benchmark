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
#   rax : scratch
#   ymm0/xmm0 : accumulator
#   ymm1/xmm1, ymm2/xmm2 : temporaries

    .text
    .globl trmv
    .type  trmv, @function
trmv:
    xor     %r8d, %r8d                  # i = 0

.Louter:
    # r10 = L + i * n  (element row start, in bytes: i*n*8)
    mov     %r8, %rax
    imul    %rdi, %rax
    shl     $3, %rax
    lea     (%rsi,%rax,1), %r10

    mov     %rdx, %r11                  # r11 = x
    lea     1(%r8), %r9                 # count of elements for this row: i+1

    vxorpd  %ymm0, %ymm0, %ymm0        # accumulator = 0

    # ---- main loop: 4 doubles per iteration (AVX) ----
.Lvec4:
    cmp     $4, %r9
    jb      .Ltail2
    vmovupd (%r10), %ymm1
    vmulpd  (%r11), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $32, %r10
    add     $32, %r11
    sub     $4, %r9
    ja      .Lvec4

    # ---- tail: 2 doubles per iteration ----
.Ltail2:
    cmp     $2, %r9
    jb      .Lscalar
    vmovupd (%r10), %xmm1
    vmulpd  (%r11), %xmm1, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0      # VEX-128: keeps upper half of ymm0
    add     $16, %r10
    add     $16, %r11
    sub     $2, %r9

    # ---- tail: single doubles ----
.Lscalar:
    test    %r9, %r9
    jz      .Ldone
.Lscloop:
    vmovsd  (%r10), %xmm1
    vmulsd  (%r11), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %r10
    add     $8, %r11
    dec     %r9
    jnz     .Lscloop

.Ldone:
    # ---- horizontal sum of the 4 accumulator lanes ----
    vextractf128 $1, %ymm0, %xmm1    # xmm1 = lanes 2,3
    vaddpd  %xmm0, %xmm1, %xmm1      # pairwise add
    vunpckhpd %xmm1, %xmm1, %xmm1    # broadcast high element
    vaddsd  %xmm1, %xmm0, %xmm0      # total in xmm0 lane 0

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
