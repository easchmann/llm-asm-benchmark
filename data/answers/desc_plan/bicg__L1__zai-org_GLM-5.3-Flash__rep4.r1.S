# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# System V x86-64:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
#
# Computes:
#   s[j] = 0 for all j
#   q[i] = sum_j A[i*m+j] * p[j]
#   s[j] += r[i] * A[i*m+j]
#
# AVX/AVX2, no FMA, no calls.

    .text
    .globl bicg
    .type bicg, @function
bicg:
    push %rbx
    push %r12

# ---------------- Save row/s/r pointers before modifying anything ----------
    mov  %rsi, %r10              # n -> row counter (rsi now free)
    mov  %rcx, %rsi              # s base -> rsi (rcx is the s pointer we walk)
    mov  24(%rsp), %r12          # r base (after 2 pushes: [rsp+8]+16)

# ---------------- Phase 0: zero s ----------------
    vxorpd %ymm0, %ymm0, %ymm0
    mov  %rdi, %rax
    shr  $2, %rax
    test %rax, %rax
    jz   .Lzs_tail
.Lzs_vec:
    vmovupd %ymm0, (%rcx)
    add  $32, %rcx
    dec  %rax
    jnz  .Lzs_vec
.Lzs_tail:
    mov  %rdi, %rax
    and  $3, %rax
    test %rax, %rax
    jz   .Lrow
    vxorpd %xmm7, %xmm7, %xmm7
.Lzs_scalar:
    vmovsd %xmm7, (%rcx)
    add  $8, %rcx
    dec  %rax
    jnz  .Lzs_scalar

# ---------------- Outer loop over rows ----------------
.Lrow:
    vxorpd %ymm0, %ymm0, %ymm0   # vector dot accumulator for q[i]
    vxorpd %xmm6, %xmm6, %xmm6   # scalar (tail) dot accumulator
    mov  %rsi, %rcx              # s current pointer -> back to s base
    mov  %r9,  %rbx              # p current pointer -> p base
    vbroadcastsd (%r12), %ymm1   # r[i] in all lanes of ymm1

    mov  %rdi, %r11
    shr  $2, %r11
    test %r11, %r11
    jz   .Ltail

# ---------------- Vector inner loop: blocks of 4 columns ----------------
.Lvloop:
    vmovupd (%rdx), %ymm2        # A[i*m+j .. j+3]
    vmovupd (%rbx), %ymm3        # p[j .. j+3]
    vmulpd  %ymm2, %ymm3, %ymm5  # A*p
    vaddpd  %ymm5, %ymm0, %ymm0  # accumulate dot product
    vmulpd  %ymm1, %ymm2, %ymm5  # r[i]*A
    vmovupd (%rcx), %ymm4        # s[j .. j+3]
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx)
    add  $32, %rdx
    add  $32, %rbx
    add  $32, %rcx
    dec  %r11
    jnz  .Lvloop

# ---------------- Scalar tail loop: remaining m & 3 columns ----------------
.Ltail:
    mov  %rdi, %r11
    and  $3, %r11
    test %r11, %r11
    jz   .Lreduce
.Lsloop:
    vmovsd (%rdx), %xmm2         # A[i*m+j]
    vmovsd (%rbx), %xmm3         # p[j]
    vmulsd %xmm2, %xmm3, %xmm5   # A*p
    vaddsd %xmm5, %xmm6, %xmm6   # accumulate tail dot product
    vmulsd %xmm1, %xmm2, %xmm5   # r[i]*A (low lane of ymm1 is r[i])
    vmovsd (%rcx), %xmm4         # s[j]
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%rcx)
    add  $8, %rdx
    add  $8, %rbx
    add  $8, %rcx
    dec  %r11
    jnz  .Lsloop

# ---------------- Horizontal reduction of q[i] and next row ----------------
.Lreduce:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0  # lanes: s0+s2, s1+s3
    vhaddpd %xmm0, %xmm0, %xmm0  # low lane: s0+s1+s2+s3
    vaddsd  %xmm6, %xmm0, %xmm0  # add scalar tail sum
    vmovsd  %xmm0, (%r8)         # q[i]
    add  $8, %r8                 # next q element
    add  $8, %r12                # next r element
    dec  %r10
    jnz  .Lrow

    pop %r12
    pop %rbx
    ret
