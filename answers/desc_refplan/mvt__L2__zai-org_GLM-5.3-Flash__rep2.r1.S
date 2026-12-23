# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# computes:  x1 += A * y_1;  x2 += A^T * y_2
#
# System V AMD64, AT&T syntax (GNU as), Linux.
# AVX (256-bit) used; no AVX-512.
#
# Bug fixed vs. previous version: the vector column loop was a do-while whose
# guard sat only at the bottom, so when n < 4 (limit == 0) the body still ran
# once, reading/writing 32 bytes of A/y_1/x2 past the end of the arrays
# (detected as "write outside x2").  An entry guard is now performed before
# the first vector iteration.

    .text
    .globl  mvt
    .p2align 4

# Register map at entry:
#   %rdi = n
#   %rsi = x1
#   %rdx = x2
#   %rcx = y_1
#   %r8  = y_2
#   %r9  = A
#
# Internally:
#   %r9  = pointer to current row of A (advanced by 8*n per row)
#   %r10 = row index i
#   %r11 = column index j
#   %rax = n & -4  (vectorizable column count; may be 0)
#   %rbx = 8*n     (row stride in bytes; callee-saved, pushed/popped)
#   %ymm2 = row dot-product accumulator (4 lanes)
#   %ymm3 = y_2[i] broadcast
#   %ymm4, %ymm5 = temporaries

mvt:
    push    %rbx                   # caller expects %rbx preserved
    mov     %rdi, %rax
    and     $-4, %rax              # rax = n & ~3  (multiple of 4)
    mov     %rdi, %rbx
    shl     $3, %rbx               # rbx = 8*n (bytes per row of A)
    xor     %r10d, %r10d           # i = 0

.Lrow_loop:                        # n >= 1, so row 0 always exists
    vxorps  %ymm2, %ymm2, %ymm2    # dot product accumulator for row i
    vbroadcastsd (%r8,%r10,8), %ymm3   # ymm3 = y_2[i] in all lanes

    # ---- vectorized part over columns j = 0 .. (n & ~3) step 4 ----
    xor     %r11d, %r11d           # j = 0
    cmp     %rax, %r11
    jae     .Lreduce               # no full group of 4 columns -> all scalar
.Lvec_loop:
    vmovupd (%r9,%r11,8), %ymm4    # A[i][j..j+3]
    vmulpd  (%rcx,%r11,8), %ymm4, %ymm5   # A[i][j..j+3] * y_1[j..j+3]
    vaddpd  %ymm5, %ymm2, %ymm2    # accumulate row dot product (x1)
    vmulpd  %ymm3, %ymm4, %ymm4    # A[i][j..j+3] * y_2[i]
    vaddpd  (%rdx,%r11,8), %ymm4, %ymm4   # += x2[j..j+3]
    vmovupd %ymm4, (%rdx,%r11,8)   # store back x2[j..j+3]
    add     $4, %r11
    cmp     %rax, %r11
    jb      .Lvec_loop

.Lreduce:
    # ---- reduce the 4 lanes of the dot product to a scalar ----
    vextractf128 $1, %ymm2, %xmm0  # xmm0 = lanes 2,3
    vaddpd  %xmm2, %xmm0, %xmm0    # xmm0 = (l0+l2, l1+l3)
    vshufpd $1, %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0    # xmm0 = total sum

    # ---- scalar tail over columns j = (n & ~3) .. n-1 ----
    vmovsd  (%r8,%r10,8), %xmm4    # y_2[i] as scalar
.Ltail_loop:
    cmp     %rdi, %r11
    jae     .Ltail_done
    vmovsd  (%r9,%r11,8), %xmm1    # A[i][j]
    vmulsd  (%rcx,%r11,8), %xmm1, %xmm5   # A[i][j] * y_1[j]
    vaddsd  %xmm5, %xmm0, %xmm0    # accumulate for x1[i]
    vmulsd  %xmm4, %xmm1, %xmm5    # A[i][j] * y_2[i]
    vaddsd  (%rdx,%r11,8), %xmm5, %xmm5   # += x2[j]
    vmovsd  %xmm5, (%rdx,%r11,8)   # store x2[j]
    add     $1, %r11
    jmp     .Ltail_loop
.Ltail_done:
    # ---- x1[i] += row sum ----
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)

    # advance to next row of A
    add     %rbx, %r9
    add     $1, %r10
    cmp     %rdi, %r10
    jb      .Lrow_loop

    vzeroupper
    pop     %rbx
    ret
    .size   mvt, . - mvt
