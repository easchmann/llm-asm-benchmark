# =============================================================================
#  syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
#  Row-major matrices: C is n x n, A is n x m.  For every row i in [0,n):
#      C[i][0..i] *= beta
#      C[i][j]    += alpha * A[i][k] * A[j][k]   (k = 0..m-1, j = 0..i)
#  Only the lower triangle including the diagonal of C is written; the upper
#  triangle is left completely untouched.  C and A do not overlap, n,m >= 1.
#
#  Structure of this implementation:
#   * the beta scaling is done with contiguous SIMD over j (bit-identical to
#     the scalar loop),
#   * the rank-m update is evaluated as row dot-products with *contiguous*
#     8-wide loads of A: for 4 columns j at a time the products
#     alpha*A[i][k]*A[j][k] are accumulated in 8 ymm accumulators (one per
#     k-lane partition) while sweeping k, horizontally summed, and added to
#     the beta-scaled C entries,
#   * tail of 0..7 k values is handled with scalar multiply/adds, tail of
#     0..3 remaining columns j is handled one column per dot-product loop,
#   * plain mul/add (no FMA) so "alpha*A[i][k] * A[j][k]" keeps its two
#     rounding steps and the accumulation keeps separate rounding.
#
#  System V AMD64 ABI, GNU assembler, AT&T syntax.  Only SSE2/AVX used.
#  Arguments: n=rdi  m=rsi  alpha=xmm0  beta=xmm1  C=rdx  A=rcx
# =============================================================================
    .text
    .globl  syrk
    .type   syrk, @function
    .p2align 4
syrk:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $96, %rsp
    #  stack frame:   0(%rsp)  beta scalar      8(%rsp)  alpha scalar
    #                16(%rsp) s_tail[0..6]     72(%rsp) C base
    #                80(%rsp) 8*n
    mov     %rdi, %r15                  # r15 = n
    mov     %rsi, %r14                  # r14 = m
    mov     %rcx, %r12                  # r12 = A
    mov     %rdx, 72(%rsp)              # C base
    mov     %r14, %r13
    shl     $3, %r13                    # r13 = 8*m (A row stride, bytes)
    mov     %r15, %rax
    shl     $3, %rax
    mov     %rax, 80(%rsp)              # 8*n (C row stride, bytes)
    vmovsd  %xmm1, (%rsp)               # beta scalar
    vbroadcastsd (%rsp), %ymm9          # ymm9 = beta broadcast
    vmovsd  %xmm0, 8(%rsp)              # alpha scalar
    vbroadcastsd 8(%rsp), %ymm8         # ymm8 = alpha broadcast

    xor     %r10d, %r10d                # r10 = i
.Li_loop:
    # ---------------- pointer setup for row i ----------------
    mov     80(%rsp), %rax
    mov     %r10, %rcx
    imul    %rax, %rcx                  # i * 8n
    add     72(%rsp), %rcx
    mov     %rcx, %rsi                  # rsi = &C[i*n]
    mov     %r10, %rcx
    imul    %r13, %rcx                  # i * 8m
    add     %r12, %rcx
    mov     %rcx, %r8                   # r8  = &A[i*m]
    lea     1(%r10), %r11               # r11 = len = i+1  (columns 0..i)

    # ---------------- C[i][0..i] *= beta ----------------
    mov     %rsi, %rdx
    lea     1(%r10), %rcx
    and     $-4, %rcx                   # length of 4-wide part
    jz      .Lbeta_tail
.Lbeta_vec:
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm9, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)
    add     $32, %rdx
    sub     $4, %rcx
    jnz     .Lbeta_vec
.Lbeta_tail:
    lea     1(%r10), %rdi
    and     $3, %rdi
    jz      .Lbeta_done
    vmovsd  (%rsp), %xmm5               # beta scalar
.Lbeta_sloop:
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm5, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)
    add     $8, %rdx
    dec     %rdi
    jnz     .Lbeta_sloop
.Lbeta_done:

    # ------- s_tail[t] = alpha * A[i][kvec+t]  (t = 0 .. m%8-1) -------
    mov     %r14, %rcx
    and     $7, %rcx                    # ktail = m & 7
    jz      .Lno_stail
    mov     %r14, %rdx
    and     $-8, %rdx                   # kvec = m & ~7
    lea     (%r8,%rdx,8), %rdx          # &A[i][kvec]
    vmovsd  8(%rsp), %xmm4              # alpha scalar
    xor     %eax, %eax
.Lst_loop:
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, 16(%rsp,%rax,8)
    add     $8, %rdx
    inc     %rax
    cmp     %rcx, %rax
    jb      .Lst_loop
.Lno_stail:

    xor     %edi, %edi                  # rdi = j cursor

    # ================= update: columns in blocks of 4 =================
.Lblk_top:
    lea     4(%rdi), %rax
    cmp     %r11, %rax
    ja      .Ljtail_top                 # fewer than 4 columns remain
    mov     %rdi, %rax
    imul    %r13, %rax
    add     %r12, %rax                  # rax = &A[j0][0]
    lea     (%rax,%r13), %rcx           # rcx = &A[j0+1][0]
    lea     (%rax,%r13,2), %rdx         # rdx = &A[j0+2][0]
    lea     (%rdx,%r13), %rbx           # rbx = &A[j0+3][0]
    mov     %r8, %r9                    # r9  = &A[i][0]

    vxorps  %ymm0, %ymm0, %ymm0         # accumulators (lo/hi k-partitions)
    vxorps  %ymm1, %ymm1, %ymm1         # j0
    vxorps  %ymm2, %ymm2, %ymm2         # j1
    vxorps  %ymm3, %ymm3, %ymm3
    vxorps  %ymm4, %ymm4, %ymm4         # j2
    vxorps  %ymm5, %ymm5, %ymm5
    vxorps  %ymm6, %ymm6, %ymm6         # j3
    vxorps  %ymm7, %ymm7, %ymm7

    mov     %r14, %rbp
    and     $-8, %rbp                   # kvec
    shr     $3, %rbp                    # number of 8-k chunks
    jz      .Lblk_post
.Lblk_kloop:
    vmovupd (%r9), %ymm10
    vmulpd  %ymm8, %ymm10, %ymm10       # s_lo = alpha * A[i][k .. k+3]
    vmovupd 32(%r9), %ymm11
    vmulpd  %ymm8, %ymm11, %ymm11       # s_hi = alpha * A[i][k+4 .. k+7]
    add     $64, %r9
    vmovupd (%rax), %ymm12              # A[j0][k .. k+3]
    vmulpd  %ymm10, %ymm12, %ymm12
    vaddpd  %ymm12, %ymm0, %ymm0
    vmovupd 32(%rax), %ymm13            # A[j0][k+4 .. k+7]
    vmulpd  %ymm11, %ymm13, %ymm13
    vaddpd  %ymm13, %ymm1, %ymm1
    vmovupd (%rcx), %ymm14              # j1
    vmulpd  %ymm10, %ymm14, %ymm14
    vaddpd  %ymm14, %ymm2, %ymm2
    vmovupd 32(%rcx), %ymm15
    vmulpd  %ymm11, %ymm15, %ymm15
    vaddpd  %ymm15, %ymm3, %ymm3
    vmovupd (%rdx), %ymm12              # j2
    vmulpd  %ymm10, %ymm12, %ymm12
    vaddpd  %ymm12, %ymm4, %ymm4
    vmovupd 32(%rdx), %ymm13
    vmulpd  %ymm11, %ymm13, %ymm13
    vaddpd  %ymm13, %ymm5, %ymm5
    vmovupd (%rbx), %ymm14              # j3
    vmulpd  %ymm10, %ymm14, %ymm14
    vaddpd  %ymm14, %ymm6, %ymm6
    vmovupd 32(%rbx), %ymm15
    vmulpd  %ymm11, %ymm15, %ymm15
    vaddpd  %ymm15, %ymm7, %ymm7
    add     $64, %rax
    add     $64, %rcx
    add     $64, %rdx
    add     $64, %rbx
    dec     %rbp
    jnz     .Lblk_kloop

    # ---- horizontal sums (k partitions), scalar k-tail, store C ----
.Lblk_post:                             # rax/rcx/rdx/rbx now point at &A[j][kvec]
    lea     (%rsi,%rdi,8), %r9          # &C[i][j0]
    # ---- j0 ----
    vaddpd  %ymm1, %ymm0, %ymm10
    vextractf128 $1, %ymm10, %xmm12
    vextractf128 $0, %ymm10, %xmm13
    vpermilpd $1, %xmm13, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13      # (P0+P1)
    vpermilpd $1, %xmm12, %xmm14
    vaddsd  %xmm14, %xmm12, %xmm12      # (P2+P3)
    vaddsd  %xmm12, %xmm13, %xmm13      # dot
    mov     %r14, %rbp
    and     $7, %rbp                    # ktail
    jz      .Lkt0_done
    xor     %r11d, %r11d
.Lkt0:
    vmovsd  (%rax), %xmm14              # A[j][kvec+kt]
    vmulsd  16(%rsp,%r11,8), %xmm14, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    add     $8, %rax
    inc     %r11
    cmp     %rbp, %r11
    jb      .Lkt0
.Lkt0_done:
    vmovsd  (%r9), %xmm14               # C[i][j] (beta scaled)
    vaddsd  %xmm13, %xmm14, %xmm14
    vmovsd  %xmm14, (%r9)
    add     $8, %r9
    # ---- j1 ----
    vaddpd  %ymm3, %ymm2, %ymm10
    vextractf128 $1, %ymm10, %xmm12
    vextractf128 $0, %ymm10, %xmm13
    vpermilpd $1, %xmm13, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    vpermilpd $1, %xmm12, %xmm14
    vaddsd  %xmm14, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm13, %xmm13
    mov     %r14, %rbp
    and     $7, %rbp
    jz      .Lkt1_done
    xor     %r11d, %r11d
.Lkt1:
    vmovsd  (%rcx), %xmm14
    vmulsd  16(%rsp,%r11,8), %xmm14, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    add     $8, %rcx
    inc     %r11
    cmp     %rbp, %r11
    jb      .Lkt1
.Lkt1_done:
    vmovsd  (%r9), %xmm14
    vaddsd  %xmm13, %xmm14, %xmm14
    vmovsd  %xmm14, (%r9)
    add     $8, %r9
    # ---- j2 ----
    vaddpd  %ymm5, %ymm4, %ymm10
    vextractf128 $1, %ymm10, %xmm12
    vextractf128 $0, %ymm10, %xmm13
    vpermilpd $1, %xmm13, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    vpermilpd $1, %xmm12, %xmm14
    vaddsd  %xmm14, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm13, %xmm13
    mov     %r14, %rbp
    and     $7, %rbp
    jz      .Lkt2_done
    xor     %r11d, %r11d
.Lkt2:
    vmovsd  (%rdx), %xmm14
    vmulsd  16(%rsp,%r11,8), %xmm14, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    add     $8, %rdx
    inc     %r11
    cmp     %rbp, %r11
    jb      .Lkt2
.Lkt2_done:
    vmovsd  (%r9), %xmm14
    vaddsd  %xmm13, %xmm14, %xmm14
    vmovsd  %xmm14, (%r9)
    add     $8, %r9
    # ---- j3 ----
    vaddpd  %ymm7, %ymm6, %ymm10
    vextractf128 $1, %ymm10, %xmm12
    vextractf128 $0, %ymm10, %xmm13
    vpermilpd $1, %xmm13, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    vpermilpd $1, %xmm12, %xmm14
    vaddsd  %xmm14, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm13, %xmm13
    mov     %r14, %rbp
    and     $7, %rbp
    jz      .Lkt3_done
    xor     %r11d, %r11d
.Lkt3:
    vmovsd  (%rbx), %xmm14
    vmulsd  16(%rsp,%r11,8), %xmm14, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    add     $8, %rbx
    inc     %r11
    cmp     %rbp, %r11
    jb      .Lkt3
.Lkt3_done:
    vmovsd  (%r9), %xmm14
    vaddsd  %xmm13, %xmm14, %xmm14
    vmovsd  %xmm14, (%r9)

    add     $4, %rdi
    lea     1(%r10), %r11               # restore len
    jmp     .Lblk_top

    # ================= remaining 0..3 columns (one at a time) =================
.Ljtail_top:
    cmp     %r11, %rdi
    jae     .Li_next                    # all j <= i done for this row
    mov     %r8, %r9                    # r9  = &A[i][0]
    mov     %rdi, %rax
    imul    %r13, %rax
    add     %r12, %rax                  # rax = &A[j][0]
    vxorps  %ymm0, %ymm0, %ymm0
    vxorps  %ymm1, %ymm1, %ymm1
    mov     %r14, %rbp
    and     $-8, %rbp
    shr     $3, %rbp
    jz      .Lsj_post
.Lsj_kloop:
    vmovupd (%r9), %ymm10
    vmulpd  %ymm8, %ymm10, %ymm10       # alpha * A[i][k .. k+3]
    vmovupd 32(%r9), %ymm11
    vmulpd  %ymm8, %ymm11, %ymm11       # alpha * A[i][k+4 .. k+7]
    add     $64, %r9
    vmovupd (%rax), %ymm12
    vmulpd  %ymm10, %ymm12, %ymm12
    vaddpd  %ymm12, %ymm0, %ymm0
    vmovupd 32(%rax), %ymm13
    vmulpd  %ymm11, %ymm13, %ymm13
    vaddpd  %ymm13, %ymm1, %ymm1
    add     $64, %rax
    dec     %rbp
    jnz     .Lsj_kloop
.Lsj_post:
    vaddpd  %ymm1, %ymm0, %ymm10
    vextractf128 $1, %ymm10, %xmm12
    vextractf128 $0, %ymm10, %xmm13
    vpermilpd $1, %xmm13, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    vpermilpd $1, %xmm12, %xmm14
    vaddsd  %xmm14, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm13, %xmm13
    mov     %r14, %rbp
    and     $7, %rbp
    jz      .Lsj_ktdone
    xor     %r11d, %r11d
.Lsj_kt:
    vmovsd  (%rax), %xmm14
    vmulsd  16(%rsp,%r11,8), %xmm14, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    add     $8, %rax
    inc     %r11
    cmp     %rbp, %r11
    jb      .Lsj_kt
.Lsj_ktdone:
    lea     (%rsi,%rdi,8), %rdx         # &C[i][j]
    vmovsd  (%rdx), %xmm14
    vaddsd  %xmm13, %xmm14, %xmm14
    vmovsd  %xmm14, (%rdx)
    inc     %rdi
    lea     1(%r10), %r11               # restore len
    jmp     .Ljtail_top

.Li_next:
    inc     %r10                        # next row i
    cmp     %r15, %r10
    jb      .Li_loop

    vzeroupper
    add     $96, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
