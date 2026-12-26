# mm2.S — 2MM kernel in x86-64 assembly (GNU as, AT&T syntax)
#
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# tmp(i,j) = alpha * sum_k A(i,k) * B(k,j)
# D(i,j)   = beta * D(i,j) + sum_k tmp(i,k) * C(k,j)
#
# Uses AVX (256-bit) with scalar tails; no AVX-512, no FMA, no calls.

    .text
    .globl mm2
    .type mm2, @function
mm2:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $32, %rsp                # keep rsp 16-byte aligned; 32 bytes of scratch

    # Stack (after prologue): with S = rsp,
    #   S+0      : alpha (local)
    #   S+8      : beta  (local)
    #   S+16     : ni    (local)
    #   S+88     : B     (9th argument)
    #   S+96     : C     (10th argument)
    #   S+104    : D     (11th argument)
    # (56 bytes consumed by pushes + 32 bytes scratch; stack args start
    #  at return address + 8 => S+88 = entry rsp + 32 + 56 = entry + 8.)

    mov  88(%rsp), %rbx           # rbx = B
    mov  96(%rsp), %rbp           # rbp = C
    mov  104(%rsp), %r12          # r12 = D

    movsd %xmm0, (%rsp)           # save alpha
    movsd %xmm1, 8(%rsp)          # save beta
    mov   %rdi, 16(%rsp)          # save ni
    vbroadcastsd (%rsp), %ymm0    # ymm0 = alpha (vector)
    vbroadcastsd 8(%rsp), %ymm8   # ymm8 = beta  (vector)

    # Register map (persistent):
    #   rdi = ni (loop counter)   rsi = nj   rdx = nk   rcx = nl
    #   r8  = tmp base            r9  = A base
    #   rbx = B base              rbp = C base          r12 = D base
    #   rax,r10,r11,r13,r14,r15 = scratch

# -----------------------------------------------------------------
# Phase 1: for i in 0..ni-1
#   tmp[i][*] = 0
#   for k: tmp[i][*] += A[i][k] * B[k][*]
#   tmp[i][*] *= alpha
# -----------------------------------------------------------------
    mov  %r9, %r10                # r10 = A row pointer
    mov  %r8, %r11                # r11 = tmp row pointer

.Li1:
    # ---- zero tmp row [r11, nj*8) ----
    mov  %rsi, %r13
    and  $-4, %r13                # number of doubles in full 4-wide blocks
    xor  %eax, %eax
    vxorpd %xmm2, %xmm2, %xmm2
.Lzv:
    cmp  %r13, %rax
    jae  .Lzt
    vmovupd %ymm2, (%r11,%rax,8)
    add  $4, %rax
    jmp  .Lzv
.Lzt:
    cmp  %rsi, %rax               # scalar tail
    jae  .Lzdone
    vmovsd %xmm2, (%r11,%rax,8)
    inc  %rax
    jmp  .Lzt
.Lzdone:

    # ---- accumulate A[i][k] * B[k][:] into tmp row ----
    mov  %rbx, %r15               # r15 = B row pointer (advances by nj*8)
    xor  %r13d, %r13d             # k = 0
.Lk1:
    cmp  %rdx, %r13
    jae  .Lkd1
    vbroadcastsd (%r10,%r13,8), %ymm1   # ymm1 = A[i][k]
    mov  %rsi, %r14
    and  $-4, %r14
    xor  %eax, %eax
.Ljv1:
    cmp  %r14, %rax
    jae  .Ljt1
    vmulpd (%r15,%rax,8), %ymm1, %ymm2
    vaddpd (%r11,%rax,8), %ymm2, %ymm3
    vmovupd %ymm3, (%r11,%rax,8)
    add  $4, %rax
    jmp  .Ljv1
.Ljt1:
    cmp  %rsi, %rax               # scalar tail
    jae  .Lkn1
    vmulsd (%r15,%rax,8), %xmm1, %xmm2
    vaddsd (%r11,%rax,8), %xmm2, %xmm2
    vmovsd %xmm2, (%r11,%rax,8)
    inc  %rax
    jmp  .Ljt1
.Lkn1:
    lea  (%r15,%rsi,8), %r15      # B row += nj
    inc  %r13
    jmp  .Lk1
.Lkd1:

    # ---- scale tmp row by alpha ----
    mov  %rsi, %r14
    and  $-4, %r14
    xor  %eax, %eax
.Lsv1:
    cmp  %r14, %rax
    jae  .Lst1
    vmulpd (%r11,%rax,8), %ymm0, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    add  $4, %rax
    jmp  .Lsv1
.Lst1:
    cmp  %rsi, %rax               # scalar tail
    jae  .Lsd1
    vmulsd (%r11,%rax,8), %xmm0, %xmm2
    vmovsd %xmm2, (%r11,%rax,8)
    inc  %rax
    jmp  .Lst1
.Lsd1:
    lea  (%r10,%rdx,8), %r10      # A row += nk
    lea  (%r11,%rsi,8), %r11      # tmp row += nj
    dec  %rdi
    jnz  .Li1

# -----------------------------------------------------------------
# Phase 2: for i in 0..ni-1
#   D[i][*] *= beta
#   for k: D[i][*] += tmp[i][k] * C[k][*]
# -----------------------------------------------------------------
    mov  16(%rsp), %rdi           # restore ni
    mov  %r8, %r11                # r11 = tmp row pointer
    mov  %r12, %r10               # r10 = D row pointer

.Li2:
    # ---- scale D row by beta ----
    mov  %rcx, %r14
    and  $-4, %r14
    xor  %eax, %eax
.Ldv0:
    cmp  %r14, %rax
    jae  .Ldt0
    vmulpd (%r10,%rax,8), %ymm8, %ymm2
    vmovupd %ymm2, (%r10,%rax,8)
    add  $4, %rax
    jmp  .Ldv0
.Ldt0:
    cmp  %rcx, %rax               # scalar tail
    jae  .Ld0d
    vmulsd (%r10,%rax,8), %xmm8, %xmm2
    vmovsd %xmm2, (%r10,%rax,8)
    inc  %rax
    jmp  .Ldt0
.Ld0d:

    # ---- accumulate tmp[i][k] * C[k][:] into D row ----
    mov  %rbp, %r15               # r15 = C row pointer (advances by nl*8)
    xor  %r13d, %r13d             # k = 0
.Lk2:
    cmp  %rsi, %r13
    jae  .Lkd2
    vbroadcastsd (%r11,%r13,8), %ymm1   # ymm1 = tmp[i][k]
    mov  %rcx, %r14
    and  $-4, %r14
    xor  %eax, %eax
.Ljv2:
    cmp  %r14, %rax
    jae  .Ljt2
    vmulpd (%r15,%rax,8), %ymm1, %ymm2
    vaddpd (%r10,%rax,8), %ymm2, %ymm3
    vmovupd %ymm3, (%r10,%rax,8)
    add  $4, %rax
    jmp  .Ljv2
.Ljt2:
    cmp  %rcx, %rax               # scalar tail
    jae  .Lkn2
    vmulsd (%r15,%rax,8), %xmm1, %xmm2
    vaddsd (%r10,%rax,8), %xmm2, %xmm2
    vmovsd %xmm2, (%r10,%rax,8)
    inc  %rax
    jmp  .Ljt2
.Lkn2:
    lea  (%r15,%rcx,8), %r15      # C row += nl
    inc  %r13
    jmp  .Lk2
.Lkd2:
    lea  (%r10,%rcx,8), %r10      # D row += nl
    lea  (%r11,%rsi,8), %r11      # tmp row += nj
    dec  %rdi
    jnz  .Li2

    add  $32, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

    .size mm2, .-mm2
