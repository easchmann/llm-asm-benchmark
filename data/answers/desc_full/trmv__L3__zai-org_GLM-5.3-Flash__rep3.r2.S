# void trmv(long n, const double *L, const double *x, double *y)
#
# Computes y[i] = sum_{j=0..i} L[i*n + j] * x[j]  (lower triangular * vector)
#
# System V AMD64: n = rdi, L = rsi, x = rdx, y = rcx
#
# Per row i, the valid elements are L[i*n .. i*n + i].  The row segment is
# processed as: vector 16-wide (unrolled x4, accumulators ymm0..3), then
# vector 4-wide (accumulator ymm0), then a scalar tail kept in its own
# accumulator xmm5 (never mixed into the wide accumulators).  Everything is
# summed horizontally only once, after all element products are accounted
# for.  The loop guards are element-count based (r11), so the upper
# triangle of L is never read and x is never read past x[i].

    .text
    .globl  trmv
    .type   trmv, @function
    .p2align 4
trmv:
    xor     %r8d, %r8d                  # i = 0 (r8 = row index)

.Lrow_loop:
    # r9 = L + i*n*8 (row base pointer), r11 = number of valid elements (i+1)
    mov     %r8, %rax
    imul    %rdi, %rax
    lea     (%rsi,%rax,8), %r9
    lea     1(%r8), %r11
    mov     %rdx, %r10                  # r10 = running x pointer

    vxorps  %ymm0, %ymm0, %ymm0        # vector accumulators
    vxorps  %ymm1, %ymm1, %ymm1
    vxorps  %ymm2, %ymm2, %ymm2
    vxorps  %ymm3, %ymm3, %ymm3
    vxorps  %xmm5, %xmm5, %xmm5        # scalar tail accumulator

.Lvec16:                                # 16 doubles per iteration
    cmp     $16, %r11
    jb      .Lvec4
    vmovupd    (%r9), %ymm4
    vmulpd     (%r10), %ymm4, %ymm4
    vaddpd     %ymm4, %ymm0, %ymm0
    vmovupd    32(%r9), %ymm4
    vmulpd     32(%r10), %ymm4, %ymm4
    vaddpd     %ymm4, %ymm1, %ymm1
    vmovupd    64(%r9), %ymm4
    vmulpd     64(%r10), %ymm4, %ymm4
    vaddpd     %ymm4, %ymm2, %ymm2
    vmovupd    96(%r9), %ymm4
    vmulpd     96(%r10), %ymm4, %ymm4
    vaddpd     %ymm4, %ymm3, %ymm3
    add     $128, %r9
    add     $128, %r10
    sub     $16, %r11
    jmp     .Lvec16

.Lvec4:                                 # 4 doubles per iteration
    cmp     $4, %r11
    jb      .Ltail
    vmovupd (%r9), %ymm4
    vmulpd  (%r10), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $32, %r9
    add     $32, %r10
    sub     $4, %r11
    jmp     .Lvec4

.Ltail:                                 # scalar remainder (0..3 elements)
    cmp     $1, %r11
    jb      .Ldone
    vmovsd  (%r9), %xmm4
    vmulsd  (%r10), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5
    add     $8, %r9
    add     $8, %r10
    dec     %r11
    jmp     .Ltail

.Ldone:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0        # full horizontal sum of the 8 lanes
    vaddsd  %xmm5, %xmm0, %xmm0        # add the scalar tail
    vmovsd  %xmm0, (%rcx)              # y[i] = result

    add     $8, %rcx
    inc     %r8
    cmp     %rdi, %r8
    jb      .Lrow_loop

    vzeroupper
    ret
    .size   trmv, .-trmv
