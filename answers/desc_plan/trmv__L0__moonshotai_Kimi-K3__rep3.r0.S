    .text
    .globl  trmv
    .type   trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L, rdx = x, rcx = y
#
# For each row i: y[i] = sum_{j=0..i} L[i*n+j] * x[j]
# Row i's valid entries are contiguous (i+1 doubles at L + i*n), so each
# y[i] is a plain dot product. The upper triangle of L is never touched.
#
# Register use (all caller-saved; no stack frame, no calls):
#   rdi = n            rsi = moving row pointer (starts at L)
#   rdx = x            rcx = y
#   r9  = 8*n (row stride in bytes)
#   r10 = i            r11 = j (element index, in doubles)
#   rax = lim16 (later len)   r8 = lim4
#   ymm0-ymm3 = accumulators  ymm4-ymm7 = load/mul temporaries

trmv:
    leaq    0(,%rdi,8), %r9          # r9 = 8*n (row stride, bytes)
    xorl    %r10d, %r10d             # i = 0
    testq   %rdi, %rdi
    jle     .Ldone                   # n >= 1 per contract; guard anyway

    .p2align 4
.Lrow_loop:
    # length of this row's dot product: len = i + 1
    leaq    1(%r10), %rax
    movq    %rax, %r8
    andq    $-16, %rax               # rax = lim16 = len & -16
    andq    $-4,  %r8                # r8  = lim4  = len & -4

    vxorpd  %ymm0, %ymm0, %ymm0      # four independent accumulators
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorl    %r11d, %r11d             # j = 0

    # ---------- 16 doubles per iteration ----------
    cmpq    %rax, %r11
    jge     .Lmain16_done
    .p2align 4
.Lmain16:
    vmovupd   (%rdx,%r11,8), %ymm4
    vmulpd    (%rsi,%r11,8), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm0, %ymm0

    vmovupd 32(%rdx,%r11,8), %ymm5
    vmulpd  32(%rsi,%r11,8), %ymm5, %ymm5
    vaddpd    %ymm5, %ymm1, %ymm1

    vmovupd 64(%rdx,%r11,8), %ymm6
    vmulpd  64(%rsi,%r11,8), %ymm6, %ymm6
    vaddpd    %ymm6, %ymm2, %ymm2

    vmovupd 96(%rdx,%r11,8), %ymm7
    vmulpd  96(%rsi,%r11,8), %ymm7, %ymm7
    vaddpd    %ymm7, %ymm3, %ymm3

    addq    $16, %r11
    cmpq    %rax, %r11
    jl      .Lmain16
.Lmain16_done:

    # ---------- 4 doubles per iteration (runs 0..3 times) ----------
    cmpq    %r8, %r11
    jge     .Lmain4_done
    .p2align 4
.Lmain4:
    vmovupd   (%rdx,%r11,8), %ymm4
    vmulpd    (%rsi,%r11,8), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm0, %ymm0
    addq    $4, %r11
    cmpq    %r8, %r11
    jl      .Lmain4
.Lmain4_done:

    # ---------- horizontal reduction: 4 x ymm -> scalar in xmm0 ----------
    vaddpd        %ymm3, %ymm1, %ymm1
    vaddpd        %ymm2, %ymm0, %ymm0
    vaddpd        %ymm1, %ymm0, %ymm0      # ymm0 = total of 4 lanes
    vextractf128  $1, %ymm0, %xmm1
    vaddpd        %xmm1, %xmm0, %xmm0      # fold high 128 into low 128
    vunpckhpd     %xmm0, %xmm0, %xmm1      # xmm1[lo] = xmm0[hi]
    vaddsd        %xmm1, %xmm0, %xmm0      # scalar sum (+0.0 if no work done)

    # ---------- scalar tail (len % 4 elements, 0..3 times) ----------
    leaq    1(%r10), %rax                  # rax = len = i + 1
    cmpq    %rax, %r11
    jge     .Ltail_done
.Ltail:
    vmovsd    (%rsi,%r11,8), %xmm1         # L[i][j]
    vmulsd    (%rdx,%r11,8), %xmm1, %xmm1  # * x[j]
    vaddsd    %xmm1, %xmm0, %xmm0
    incq    %r11
    cmpq    %rax, %r11
    jl      .Ltail
.Ltail_done:

    vmovsd  %xmm0, (%rcx,%r10,8)           # y[i] = dot product
    addq    %r9, %rsi                      # advance L row pointer by 8*n
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
