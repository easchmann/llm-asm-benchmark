# ---------------------------------------------------------------------------
# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
#   y[0..n-1] = 0
#   for i in 0..m-1:
#       tmp[i] = sum_j A[i*n+j] * x[j]
#       for j in 0..n-1: y[j] += A[i*n+j] * tmp[i]
#
# GNU as, AT&T syntax, System V AMD64. AVX only (no FMA3, no AVX-512).
# Args: rdi=m rsi=n rdx=A rcx=x r8=y r9=tmp
# ---------------------------------------------------------------------------

    .text
    .globl  atax
    .type   atax, @function
    .p2align 4
atax:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12              # r12 = m
    mov     %rsi, %r13              # r13 = n
    mov     %rdx, %r14              # r14 = A
    mov     %rcx, %r15              # r15 = x
    mov     %r8,  %rbx              # rbx = y (base)
    mov     %r9,  %rbp              # rbp = tmp (advances one slot per row)

    # -------------------- zero y[0..n-1] --------------------
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %rbx, %rsi              # rsi = walking y pointer
    mov     %r13, %rdx              # rdx = count = n
.Lzero_loop:
    cmp     $4, %rdx
    jb      .Lzero_tail2
    vmovups %ymm0, (%rsi)
    add     $32, %rsi
    sub     $4, %rdx
    jmp     .Lzero_loop
.Lzero_tail2:
    cmp     $2, %rdx
    jb      .Lzero_tail1
    vmovups %xmm0, (%rsi)
    add     $16, %rsi
    sub     $2, %rdx
.Lzero_tail1:
    test    %rdx, %rdx
    jz      .Lzero_done
    vmovsd  %xmm0, (%rsi)
.Lzero_done:

    # -------------------- main loop over rows --------------------
    mov     %r14, %r11              # r11 = A + i*n*8 (base of row i)
    mov     %r12, %r10              # r10 = rows remaining
    .p2align 4
.Lrow_loop:
    mov     %r11, %rsi              # rsi = base of row i (needed again for AXPY)
    mov     %r11, %r8               # r8 = walking row pointer (dot product)
    mov     %r15, %rcx              # rcx = walking x pointer

    vxorpd  %ymm0, %ymm0, %ymm0     # four dot-product accumulators
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    mov     %r13, %rdx              # rdx = elements left = n
    .p2align 4
.Ldot16:
    cmp     $16, %rdx
    jb      .Ldot4
    vmovupd    (%r8),  %ymm4
    vmovupd    (%rcx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%r8),  %ymm4
    vmovupd 32(%rcx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 64(%r8),  %ymm4
    vmovupd 64(%rcx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 96(%r8),  %ymm4
    vmovupd 96(%rcx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    add     $128, %r8
    add     $128, %rcx
    sub     $16, %rdx
    jmp     .Ldot16

    .p2align 4
.Ldot4:
    cmp     $4, %rdx
    jb      .Ldot_tail2
    vmovupd (%r8),  %ymm4
    vmovupd (%rcx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $32, %r8
    add     $32, %rcx
    sub     $4, %rdx
    jmp     .Ldot4

.Ldot_tail2:
    vxorpd  %xmm6, %xmm6, %xmm6     # scalar tail accumulator
    cmp     $2, %rdx
    jb      .Ldot_tail1
    vmovupd (%r8),  %xmm4
    vmovupd (%rcx), %xmm5
    vmulpd  %xmm5, %xmm4, %xmm4
    vaddpd  %xmm4, %xmm6, %xmm6
    add     $16, %r8
    add     $16, %rcx
    sub     $2, %rdx
.Ldot_tail1:
    test    %rdx, %rdx
    jz      .Ldot_finish
    vmovsd  (%r8),  %xmm4
    vmovsd  (%rcx), %xmm5
    vmulpd  %xmm5, %xmm4, %xmm4
    vaddpd  %xmm4, %xmm6, %xmm6
    add     $8, %r8
    add     $8, %rcx
.Ldot_finish:
    # reduce 4 ymm accumulators + xmm tail to a single double
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm7
    vaddpd  %xmm7, %xmm0, %xmm0     # [s0+s2, s1+s3]
    vpermilpd $1, %xmm0, %xmm7
    vaddsd  %xmm7, %xmm0, %xmm0     # vector total
    vpermilpd $1, %xmm6, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6     # tail total (both lanes)
    vaddsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp)           # tmp[i] = dot(row_i, x)

    # -------------------- y[0..n-1] += tmp[i] * row_i --------------------
    vbroadcastsd (%rbp), %ymm6      # ymm6 = tmp[i] in every lane
    mov     %rbx, %rcx              # rcx = walking y pointer
    mov     %rsi, %r8               # r8 = walking row pointer
    mov     %r13, %rdx              # rdx = elements left = n
    .p2align 4
.Laxpy16:
    cmp     $16, %rdx
    jb      .Laxpy4
    vmovupd    (%rcx), %ymm4
    vmovupd    (%r8),  %ymm5
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4,    (%rcx)

    vmovupd 32(%rcx), %ymm4
    vmovupd 32(%r8),  %ymm5
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, 32(%rcx)

    vmovupd 64(%rcx), %ymm4
    vmovupd 64(%r8),  %ymm5
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, 64(%rcx)

    vmovupd 96(%rcx), %ymm4
    vmovupd 96(%r8),  %ymm5
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, 96(%rcx)

    add     $128, %r8
    add     $128, %rcx
    sub     $16, %rdx
    jmp     .Laxpy16

    .p2align 4
.Laxpy4:
    cmp     $4, %rdx
    jb      .Laxpy_tail2
    vmovupd (%rcx), %ymm4
    vmovupd (%r8),  %ymm5
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx)
    add     $32, %r8
    add     $32, %rcx
    sub     $4, %rdx
    jmp     .Laxpy4

.Laxpy_tail2:
    cmp     $2, %rdx
    jb      .Laxpy_tail1
    vmovupd (%rcx), %xmm4
    vmovupd (%r8),  %xmm5
    vmulpd  %xmm6, %xmm5, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vmovupd %xmm4, (%rcx)
    add     $16, %r8
    add     $16, %rcx
    sub     $2, %rdx
.Laxpy_tail1:
    test    %rdx, %rdx
    jz      .Laxpy_done
    vmovsd  (%rcx), %xmm4
    vmovsd  (%r8),  %xmm5
    vmulpd  %xmm6, %xmm5, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx)
    add     $8, %r8
    add     $8, %rcx
.Laxpy_done:
    lea     (%rsi,%r13,8), %r11     # advance r11 to next row base
    add     $8, %rbp                # advance tmp slot
    dec     %r10
    jnz     .Lrow_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   atax, . - atax
    .section .note.GNU-stack,"",@progbits
