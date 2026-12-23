# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# Computes:
#   x1[i] += sum_j A[i*n+j] * y_1[j]
#   x2[j] += A[i*n+j] * y_2[i]
#
# One pass over A per row serving both updates. AVX (256-bit), no FMA,
# no AVX-512, unaligned vector accesses only.

    .text
    .globl mvt
    .type mvt, @function
mvt:
    push %rbx
    push %r12
    push %r13

    mov  %rdi, %r13
    shl  $3, %r13            # r13 = 8*n (byte stride between A rows)
    mov  %r13, %r11
    sub  $32, %r11           # r11 = 8*n - 32 (bound for vector body; only
                             #  read when n >= 4, guarded below)
    mov  %rcx, %rbx          # rbx = y_1 base (fixed)
    mov  %rdx, %r12          # r12 = x2 base (fixed)

    # rdi = row counter i (counts down from n)
    # rsi = x1 element pointer (advanced 8 bytes per row)
    # r8  = y_2 element pointer (advanced 8 bytes per row)
    # r9  = A row base pointer (advanced 8*n bytes per row)
    # r10 = byte offset within current row (j*8)

.Lrow:
    vbroadcastsd (%r8), %ymm4        # y_2[i] in all lanes
    vxorpd      %xmm0, %xmm0, %xmm0  # vector accum = 0 (all lanes)
    vxorpd      %xmm5, %xmm5, %xmm5  # scalar tail accum = 0
    xor         %r10d, %r10d         # row offset = 0

    cmp  $32, %r13
    jb   .Ltail                      # skip vector body if fewer than 4 elements

.Lvec:
    vmovupd (%r9,%r10),  %ymm1       # A[i, j..j+3]
    vmovupd (%rbx,%r10), %ymm2       # y_1[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0      # x1 dot accumulation
    vmulpd  %ymm4, %ymm1, %ymm3      # A[i, j..j+3] * y_2[i]
    vaddpd  (%r12,%r10), %ymm3, %ymm3
    vmovupd %ymm3, (%r12,%r10)       # x2[j..j+3] += ...
    add  $32, %r10
    cmp  %r11, %r10
    jbe  .Lvec

.Ltail:
    cmp  %r13, %r10
    jae  .Lrowend                    # no remaining elements
.Ltailloop:
    vmovsd (%r9,%r10),  %xmm1        # A[i,j]
    vmulsd (%rbx,%r10), %xmm1, %xmm2 # * y_1[j]
    vaddsd %xmm2, %xmm5, %xmm5       # accumulate dot tail
    vmulsd %xmm4, %xmm1, %xmm3       # A[i,j] * y_2[i] (low lane of ymm4)
    vmovsd (%r12,%r10), %xmm7        # x2[j]
    vaddsd %xmm3, %xmm7, %xmm7
    vmovsd %xmm7, (%r12,%r10)        # x2[j] += ...
    add  $8, %r10
    cmp  %r13, %r10
    jb   .Ltailloop

.Lrowend:
    # horizontal reduction of ymm0 into xmm0 low lane
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vshufpd $1, %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    # add tail-scalar part, then original x1[i], and store
    vaddsd  %xmm5, %xmm0, %xmm0
    vaddsd  (%rsi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)

    add   $8, %rsi                   # next x1 element
    add   $8, %r8                    # next y_2 element
    add   %r13, %r9                  # next A row
    dec   %rdi
    jnz   .Lrow

    vzeroupper
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
