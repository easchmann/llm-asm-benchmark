# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes:
#   s = A^T * r   (s[j] = sum_i A[i*m+j] * r[i],  j = 0..m-1)
#   q = A   * p   (q[i] = sum_j A[i*m+j] * p[j],  i = 0..n-1)
#
# GNU as, AT&T syntax, System V AMD64 ABI.
# Uses AVX / AVX2 (no AVX-512), no external calls.

    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    push    %rbp
    mov     %rsp, %rbp
    push    %r12
    push    %r13
    push    %r14
    sub     $16, %rsp               # local slot for saved s base pointer

    # SysV args: m=%rdi n=%rsi A=%rdx s=%rcx q=%r8 p=%r9 r=16(%rbp)
    mov     16(%rbp), %r11          # %r11 = r (7th argument, on stack)
    mov     %rcx, (%rsp)            # save original s base pointer

    mov     %rdi, %r14
    shl     $3, %r14                # %r14 = m * 8  (row stride in bytes)
    mov     %rdx, %r12              # %r12 = pointer to current row of A

    # ---- zero the four vector accumulators for s -------------------------
    vxorps  %ymm0, %ymm0, %ymm0     # sacc0 (elements j = 4k+0 .. 4k+3)
    vxorps  %ymm1, %ymm1, %ymm1     # sacc1 (j = 4k+4 .. 4k+7)
    vxorps  %ymm2, %ymm2, %ymm2     # sacc2 (j = 4k+8 .. 4k+11)
    vxorps  %ymm3, %ymm3, %ymm3     # sacc3 (j = 4k+12 .. 4k+15)

.Lrow:                              # ---- Process one row i ----------------
    mov     %r12, %rax              # %rax = cursor into current row of A
    add     %r14, %r12              # advance to next row
    mov     %r9, %r10               # %r10 = cursor into p
    mov     %rdi, %r13              # %r13 = number of elements still to do
    vbroadcastsd (%r11), %ymm4     # %ymm4 = broadcast r[i] in all lanes

    # ---- zero per-row dot-product accumulators for q ---------------------
    vxorps  %ymm5, %ymm5, %ymm5     # qacc0
    vxorps  %ymm6, %ymm6, %ymm6     # qacc1
    vxorps  %ymm7, %ymm7, %ymm7     # qacc2
    vxorps  %ymm8, %ymm8, %ymm8     # qacc3

    # ---- vectorized main loop: 16 doubles per iteration -------------------
.Lv:
    cmp     $16, %r13
    jb      .Ls

    # chunk 0
    vmovupd (%rax), %ymm9
    vmovupd (%r10), %ymm13
    vmulpd  %ymm13, %ymm9, %ymm13   # A*p
    vaddpd  %ymm13, %ymm5, %ymm5
    vmulpd  %ymm4, %ymm9, %ymm13    # A*r[i]
    vaddpd  %ymm13, %ymm0, %ymm0
    # chunk 1
    vmovupd 32(%rax), %ymm10
    vmovupd 32(%r10), %ymm13
    vmulpd  %ymm13, %ymm10, %ymm13
    vaddpd  %ymm13, %ymm6, %ymm6
    vmulpd  %ymm4, %ymm10, %ymm13
    vaddpd  %ymm13, %ymm1, %ymm1
    # chunk 2
    vmovupd 64(%rax), %ymm11
    vmovupd 64(%r10), %ymm13
    vmulpd  %ymm13, %ymm11, %ymm13
    vaddpd  %ymm13, %ymm7, %ymm7
    vmulpd  %ymm4, %ymm11, %ymm13
    vaddpd  %ymm13, %ymm2, %ymm2
    # chunk 3
    vmovupd 96(%rax), %ymm12
    vmovupd 96(%r10), %ymm13
    vmulpd  %ymm13, %ymm12, %ymm13
    vaddpd  %ymm13, %ymm8, %ymm8
    vmulpd  %ymm4, %ymm12, %ymm13
    vaddpd  %ymm13, %ymm3, %ymm3

    add     $128, %rax
    add     $128, %r10
    add     $128, %rcx              # s cursor advances in lockstep
    sub     $16, %r13
    jmp     .Lv

    # ---- scalar tail loop: 1 double per iteration -------------------------
.Ls:
    vxorps  %xmm13, %xmm13, %xmm13  # scalar remainder accumulator for q
.Lsl:
    test    %r13, %r13
    jz      .Lrowend
    vmovsd  (%rax), %xmm9           # A[i*m+j]
    vmovsd  (%r10), %xmm10          # p[j]
    vmulsd  %xmm10, %xmm9, %xmm10   # A*p
    vaddsd  %xmm10, %xmm13, %xmm13  # add into scalar q remainder
    vmulsd  %xmm4, %xmm9, %xmm9     # A*r[i]
    vaddsd  (%rcx), %xmm9, %xmm9    # s[j] += A*r[i]
    vmovsd  %xmm9, (%rcx)
    add     $8, %rax
    add     $8, %r10
    add     $8, %rcx
    dec     %r13
    jmp     .Lsl

.Lrowend:
    # ---- finish q[i]: horizontal sum of the four accumulators ------------
    vaddpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm8, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    vextractf128 $1, %ymm5, %xmm0
    vaddpd  %xmm0, %ymm5, %ymm0     # pair sums in low/high halves
    vaddpd  %xmm13, %xmm0, %xmm0    # fold in scalar remainder (lane 0)
    vhaddpd %xmm0, %xmm0, %xmm0     # total dot product in lane 0
    vmovsd  %xmm0, (%r8)            # q[i] = result
    add     $8, %r8
    add     $8, %r11                # next r[i]

    dec     %rsi                    # row counter
    jnz     .Lrow

    # ---- store the s accumulators back -----------------------------------
    mov     (%rsp), %rax            # original s base
    vmovupd %ymm0, (%rax)
    vmovupd %ymm1, 32(%rax)
    vmovupd %ymm2, 64(%rax)
    vmovupd %ymm3, 96(%rax)

    add     $16, %rsp
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret
    .size   bicg, . - bicg
