# ---------------------------------------------------------------------------
# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
#   A is m x n, row-major:  A[i*n + j]
#   x, y : n doubles      (y is output only -> zero it first)
#   tmp  : m doubles      (scratch)
#
#   for i in 0..m-1:
#       tmp[i] = sum_j A[i][j] * x[j]
#       for j in 0..n-1:
#           y[j]   = y[j] + A[i][j] * tmp[i]
#
# System V AMD64, GNU as, AT&T syntax.  Uses AVX/AVX2 (no AVX-512, no FMA).
#
# Register allocation:
#   rbx : rows remaining (m)
#   rbp : tmp write cursor
#   r12 : n
#   r13 : current row base pointer of A
#   r14 : x base pointer
#   r15 : y base pointer
#   rax, rdx, rcx : per-loop pointers / counters   (caller-saved scratch)
#   ymm0 : broadcast of tmp[i]
#   ymm1, ymm4 : dot product accumulators
#   xmm5 : scalar tail accumulator (separate reg so VEX.128 ops cannot
#          clobber the high lanes of the vector accumulators)
#   ymm2, ymm3, xmm2, xmm3 : scratch
# ---------------------------------------------------------------------------

    .text
    .globl  atax
    .type   atax, @function
    .p2align 4
atax:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rsi, %r12              # n
    mov     %rdx, %r13              # A
    mov     %rcx, %r14              # x
    mov     %r8,  %r15              # y
    mov     %r9,  %rbp              # tmp
    mov     %rdi, %rbx              # rows remaining

    # ---------------------- y[0..n-1] = 0 ----------------------------
    mov     %r15, %rax
    mov     %r12, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0     # 4 doubles of zero
.Lzero_vec:
    cmp     $4, %rcx
    jb      .Lzero_tail
    vmovupd %ymm0, (%rax)
    add     $32, %rax
    sub     $4, %rcx
    jmp     .Lzero_vec
.Lzero_tail:
    test    %rcx, %rcx
    je      .Lzero_done
.Lzero_scalar:
    vmovsd  %xmm0, (%rax)
    add     $8, %rax
    dec     %rcx
    jne     .Lzero_scalar
.Lzero_done:

    # ---------------------- row loop ---------------------------------
.Lrow:
    test    %rbx, %rbx
    je      .Ldone

    # ---- tmp[i] = sum_j A[i][j] * x[j] ------------------------------
    vxorpd  %ymm1, %ymm1, %ymm1     # accumulator A (lanes 0..3)
    vxorpd  %ymm4, %ymm4, %ymm4     # accumulator B (unroll, hides add latency)
    vxorpd  %xmm5, %xmm5, %xmm5     # scalar tail accumulator
    mov     %r13, %rax              # row pointer
    mov     %r14, %rdx              # x pointer
    mov     %r12, %rcx              # j remaining
.Ldot8:
    cmp     $8, %rcx
    jb      .Ldot4
    vmovupd (%rax), %ymm2
    vmulpd  (%rdx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd 32(%rax), %ymm2
    vmulpd  32(%rdx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    add     $64, %rax
    add     $64, %rdx
    sub     $8, %rcx
    jmp     .Ldot8
.Ldot4:
    cmp     $4, %rcx
    jb      .Ldot_tail_test
    vmovupd (%rax), %ymm2
    vmulpd  (%rdx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    add     $32, %rax
    add     $32, %rdx
    sub     $4, %rcx
    jmp     .Ldot4
.Ldot_tail_test:
    test    %rcx, %rcx
    je      .Ldot_hsum
.Ldot_scalar:
    vmovsd  (%rax), %xmm2           # A[i][j]
    vmulsd  (%rdx), %xmm2, %xmm2    # * x[j]
    vaddsd  %xmm2, %xmm5, %xmm5
    add     $8, %rax
    add     $8, %rdx
    dec     %rcx
    jne     .Ldot_scalar
.Ldot_hsum:                         # horizontal add of the accumulators
    vaddpd  %ymm4, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2   # xmm2 = {s2, s3}
    vaddpd  %xmm1, %xmm2, %xmm2     # xmm2 = {s0+s2, s1+s3}
    vpermilpd $1, %xmm2, %xmm3      # xmm3 = {s1+s3, s0+s2}
    vaddsd  %xmm3, %xmm2, %xmm2     # total sum
    vaddsd  %xmm5, %xmm2, %xmm2     # + scalar tail
    vmovsd  %xmm2, (%rbp)           # tmp[i]

    vbroadcastsd %xmm2, %ymm0       # ymm0 = {t, t, t, t}

    # ---- y[j] += A[i][j] * tmp[i] -----------------------------------
    mov     %r13, %rax              # row pointer
    mov     %r15, %rdx              # y pointer
    mov     %r12, %rcx              # j remaining
.Lupd8:
    cmp     $8, %rcx
    jb      .Lupd4
    vmovupd (%rax), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  (%rdx), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    vmovupd 32(%rax), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  32(%rdx), %ymm2, %ymm2
    vmovupd %ymm2, 32(%rdx)
    add     $64, %rax
    add     $64, %rdx
    sub     $8, %rcx
    jmp     .Lupd8
.Lupd4:
    cmp     $4, %rcx
    jb      .Lupd_tail_test
    vmovupd (%rax), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  (%rdx), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    add     $32, %rax
    add     $32, %rdx
    sub     $4, %rcx
    jmp     .Lupd4
.Lupd_tail_test:
    test    %rcx, %rcx
    je      .Lnext
.Lupd_scalar:
    vmovsd  (%rax), %xmm2           # A[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2     # * tmp[i]
    vaddsd  (%rdx), %xmm2, %xmm2    # + y[j]
    vmovsd  %xmm2, (%rdx)           # y[j] = result
    add     $8, %rax
    add     $8, %rdx
    dec     %rcx
    jne     .Lupd_scalar
.Lnext:
    lea     (%r13,%r12,8), %r13     # advance A to next row (+= n doubles)
    add     $8, %rbp                # advance tmp cursor
    dec     %rbx
    jmp     .Lrow

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
