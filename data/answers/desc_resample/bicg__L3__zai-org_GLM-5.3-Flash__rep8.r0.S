# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes:
#   s[j] += A[i][j] * r[i]   for all i, j   (s = A^T * r)
#   q[i]  = sum_j A[i][j]*p[j]              (q = A * p)
#
# System V ABI:
#   rdi=m  rsi=n  rdx=A  rcx=s  r8=q  r9=p  16(%rsp)=r  (after push %rbx)

    .text
    .globl  bicg
    .type   bicg, @function
    .p2align 4
bicg:
    push    %rbx
    mov     16(%rsp), %r10          # %r10 = r
    mov     %rcx, %rbx              # %rbx = s base (reset each row)

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator for q[i]
    vxorpd  %xmm6, %xmm6, %xmm6     # scalar accumulator for q[i] tail
    vbroadcastsd (%r10), %ymm5      # broadcast r[i] to all lanes

    # ---- vectorized main loop: 4 columns per iteration ----
    mov     %rdi, %r11
    shr     $2, %r11                # number of full 4-column blocks
    test    %r11, %r11
    jz      .Ltail
.Lblk_loop:
    vmovupd (%rdx), %ymm1           # A[i][j..j+3]
    vmulpd  %ymm1, %ymm5, %ymm3     # A[i][j..j+3] * r[i]
    vmovupd (%rcx), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx)           # s[j..j+3] += A[i][j..j+3] * r[i]
    vmulpd  (%r9), %ymm1, %ymm2     # A[i][j..j+3] * p[j..j+3]
    vaddpd  %ymm2, %ymm0, %ymm0     # accumulate q[i]
    add     $32, %rdx
    add     $32, %r9
    add     $32, %rcx
    dec     %r11
    jnz     .Lblk_loop

    # ---- scalar tail: remaining (m % 4) columns ----
.Ltail:
    mov     %rdi, %rax
    and     $3, %rax
    jz      .Lq_store
.Lscl_loop:
    vmovsd  (%rdx), %xmm1
    vmulsd  (%r9), %xmm1, %xmm1     # a = A[i][j] * p[j]
    vmulsd  %xmm5, %xmm1, %xmm2     # a * r[i]
    vaddsd  (%rcx), %xmm2, %xmm3
    vmovsd  %xmm3, (%rcx)           # s[j] += a * r[i]
    vaddsd  %xmm1, %xmm6, %xmm6     # accumulate q[i] tail
    add     $8, %rdx
    add     $8, %r9
    add     $8, %rcx
    dec     %rax
    jnz     .Lscl_loop

    # ---- reduce q accumulator and store q[i] ----
.Lq_store:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm1     # [a0+a2, a1+a3]
    vhaddpd %xmm1, %xmm1, %xmm1     # total sum in low lane
    vaddsd  %xmm6, %xmm1, %xmm1     # add scalar tail sum
    vmovsd  %xmm1, (%r8)            # q[i] = total
    add     $8, %r8

    # %rdx (A row pointer) and %r9 (p pointer) have already been
    # advanced by exactly m*8 bytes by the block + tail loops.
    add     $8, %r10                # next element of r
    dec     %rsi
    jnz     .Lrow_loop

    pop     %rbx
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
