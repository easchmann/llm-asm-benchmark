# ============================================================================
#  void mm2(long ni, long nj, long nk, long nl,
#           double alpha, double beta,
#           double *tmp, const double *A, const double *B,
#           const double *C, double *D)
#
#       tmp[i][j] = alpha * sum_{k<nk} A[i][k] * B[k][j]
#       D[i][j]   = beta*D[i][j] + sum_{k<nj} tmp[i][k] * C[k][j]
#
#  Both phases are expressed as repeated "rank-k update of one output row":
#       row[j] += s0*P0[j] + s1*P1[j] + s2*P2[j] + s3*P3[j]
#  Phase 1: row = tmp[i][:], Pt = B[k+t][:], st = alpha*A[i][k+t]
#  Phase 2: row = D[i][:],   Pt = C[k+t][:], st = tmp[i][k+t]
#  This gives unit-stride access to every array and keeps the destination
#  row in registers across four reduction steps.
#
#  Incoming: rdi=ni rsi=nj rdx=nk rcx=nl  xmm0=alpha xmm1=beta
#            r8=tmp r9=A  16(%rbp)=B 24(%rbp)=C 32(%rbp)=D
#
#  Frame (below the saved callee-saved registers):
#    -56 ni  -64 nj  -72 nk  -80 nl
#    -88 tmp -96 A  -104 B  -112 C  -120 D  -128 i
#  Persistent vector registers: ymm12 = alpha broadcast, ymm13 = beta broadcast
#  AVX/AVX2 only (no AVX-512, no FMA assumed).
# ============================================================================

        .text
        .globl  mm2
        .type   mm2, @function

# ---------------------------------------------------------------------------
# KERN4 : row[j] += s0*P0[j] + s1*P1[j] + s2*P2[j] + s3*P3[j]   (j < n)
#   in : %rdi = row, %rcx = n, %r8/%r9/%r10/%r11 = P0..P3
#        %ymm4..%ymm7 = broadcast s0..s3
#   clobbers: %rsi %rdx, %ymm0-%ymm3, %ymm8-%ymm11
# ---------------------------------------------------------------------------
.macro  KERN4
        xor     %esi, %esi                  # byte offset into the row
        mov     %rcx, %rdx                  # remaining elements
10:     cmp     $16, %rdx
        jl      20f
        vmovupd   (%rdi,%rsi), %ymm0
        vmovupd 32(%rdi,%rsi), %ymm1
        vmovupd 64(%rdi,%rsi), %ymm2
        vmovupd 96(%rdi,%rsi), %ymm3

        vmulpd    (%r8,%rsi), %ymm4, %ymm8
        vmulpd  32(%r8,%rsi), %ymm4, %ymm9
        vmulpd  64(%r8,%rsi), %ymm4, %ymm10
        vmulpd  96(%r8,%rsi), %ymm4, %ymm11
        vaddpd  %ymm8,  %ymm0, %ymm0
        vaddpd  %ymm9,  %ymm1, %ymm1
        vaddpd  %ymm10, %ymm2, %ymm2
        vaddpd  %ymm11, %ymm3, %ymm3

        vmulpd    (%r9,%rsi), %ymm5, %ymm8
        vmulpd  32(%r9,%rsi), %ymm5, %ymm9
        vmulpd  64(%r9,%rsi), %ymm5, %ymm10
        vmulpd  96(%r9,%rsi), %ymm5, %ymm11
        vaddpd  %ymm8,  %ymm0, %ymm0
        vaddpd  %ymm9,  %ymm1, %ymm1
        vaddpd  %ymm10, %ymm2, %ymm2
        vaddpd  %ymm11, %ymm3, %ymm3

        vmulpd    (%r10,%rsi), %ymm6, %ymm8
        vmulpd  32(%r10,%rsi), %ymm6, %ymm9
        vmulpd  64(%r10,%rsi), %ymm6, %ymm10
        vmulpd  96(%r10,%rsi), %ymm6, %ymm11
        vaddpd  %ymm8,  %ymm0, %ymm0
        vaddpd  %ymm9,  %ymm1, %ymm1
        vaddpd  %ymm10, %ymm2, %ymm2
        vaddpd  %ymm11, %ymm3, %ymm3

        vmulpd    (%r11,%rsi), %ymm7, %ymm8
        vmulpd  32(%r11,%rsi), %ymm7, %ymm9
        vmulpd  64(%r11,%rsi), %ymm7, %ymm10
        vmulpd  96(%r11,%rsi), %ymm7, %ymm11
        vaddpd  %ymm8,  %ymm0, %ymm0
        vaddpd  %ymm9,  %ymm1, %ymm1
        vaddpd  %ymm10, %ymm2, %ymm2
        vaddpd  %ymm11, %ymm3, %ymm3

        vmovupd %ymm0,   (%rdi,%rsi)
        vmovupd %ymm1, 32(%rdi,%rsi)
        vmovupd %ymm2, 64(%rdi,%rsi)
        vmovupd %ymm3, 96(%rdi,%rsi)
        add     $128, %rsi
        sub     $16, %rdx
        jmp     10b

20:     cmp     $4, %rdx                    # 4-wide tail
        jl      30f
        vmovupd (%rdi,%rsi), %ymm0
        vmulpd  (%r8,%rsi),  %ymm4, %ymm8
        vmulpd  (%r9,%rsi),  %ymm5, %ymm9
        vmulpd  (%r10,%rsi), %ymm6, %ymm10
        vmulpd  (%r11,%rsi), %ymm7, %ymm11
        vaddpd  %ymm8,  %ymm9,  %ymm8
        vaddpd  %ymm10, %ymm11, %ymm10
        vaddpd  %ymm8,  %ymm10, %ymm8
        vaddpd  %ymm8,  %ymm0,  %ymm0
        vmovupd %ymm0, (%rdi,%rsi)
        add     $32, %rsi
        sub     $4, %rdx
        jmp     20b

30:     test    %rdx, %rdx                  # scalar tail
        jle     40f
        vmovsd  (%rdi,%rsi), %xmm0
        vmulsd  (%r8,%rsi),  %xmm4, %xmm8
        vmulsd  (%r9,%rsi),  %xmm5, %xmm9
        vmulsd  (%r10,%rsi), %xmm6, %xmm10
        vmulsd  (%r11,%rsi), %xmm7, %xmm11
        vaddsd  %xmm8,  %xmm9,  %xmm8
        vaddsd  %xmm10, %xmm11, %xmm10
        vaddsd  %xmm8,  %xmm10, %xmm8
        vaddsd  %xmm8,  %xmm0,  %xmm0
        vmovsd  %xmm0, (%rdi,%rsi)
        add     $8, %rsi
        dec     %rdx
        jmp     30b
40:
.endm

# ---------------------------------------------------------------------------
# KERN1 : row[j] += s0*P0[j]   (j < n)
#   in : %rdi = row, %rcx = n, %r8 = P0, %ymm4 = broadcast s0
#   clobbers: %rsi %rdx, %ymm0-%ymm3, %ymm8-%ymm11
# ---------------------------------------------------------------------------
.macro  KERN1
        xor     %esi, %esi
        mov     %rcx, %rdx
10:     cmp     $16, %rdx
        jl      20f
        vmulpd    (%r8,%rsi), %ymm4, %ymm8
        vmulpd  32(%r8,%rsi), %ymm4, %ymm9
        vmulpd  64(%r8,%rsi), %ymm4, %ymm10
        vmulpd  96(%r8,%rsi), %ymm4, %ymm11
        vaddpd    (%rdi,%rsi), %ymm8,  %ymm0
        vaddpd  32(%rdi,%rsi), %ymm9,  %ymm1
        vaddpd  64(%rdi,%rsi), %ymm10, %ymm2
        vaddpd  96(%rdi,%rsi), %ymm11, %ymm3
        vmovupd %ymm0,   (%rdi,%rsi)
        vmovupd %ymm1, 32(%rdi,%rsi)
        vmovupd %ymm2, 64(%rdi,%rsi)
        vmovupd %ymm3, 96(%rdi,%rsi)
        add     $128, %rsi
        sub     $16, %rdx
        jmp     10b
20:     cmp     $4, %rdx
        jl      30f
        vmulpd  (%r8,%rsi), %ymm4, %ymm8
        vaddpd  (%rdi,%rsi), %ymm8, %ymm0
        vmovupd %ymm0, (%rdi,%rsi)
        add     $32, %rsi
        sub     $4, %rdx
        jmp     20b
30:     test    %rdx, %rdx
        jle     40f
        vmulsd  (%r8,%rsi), %xmm4, %xmm8
        vaddsd  (%rdi,%rsi), %xmm8, %xmm0
        vmovsd  %xmm0, (%rdi,%rsi)
        add     $8, %rsi
        dec     %rdx
        jmp     30b
40:
.endm

# ---------------------------------------------------------------------------
# ZEROROW : row[j] = 0   (j < n)      in: %rdi = row, %rcx = n
# ---------------------------------------------------------------------------
.macro  ZEROROW
        xor     %esi, %esi
        mov     %rcx, %rdx
        vxorpd  %xmm0, %xmm0, %xmm0
10:     cmp     $16, %rdx
        jl      20f
        vmovupd %ymm0,   (%rdi,%rsi)
        vmovupd %ymm0, 32(%rdi,%rsi)
        vmovupd %ymm0, 64(%rdi,%rsi)
        vmovupd %ymm0, 96(%rdi,%rsi)
        add     $128, %rsi
        sub     $16, %rdx
        jmp     10b
20:     cmp     $4, %rdx
        jl      30f
        vmovupd %ymm0, (%rdi,%rsi)
        add     $32, %rsi
        sub     $4, %rdx
        jmp     20b
30:     test    %rdx, %rdx
        jle     40f
        vmovsd  %xmm0, (%rdi,%rsi)
        add     $8, %rsi
        dec     %rdx
        jmp     30b
40:
.endm

# ---------------------------------------------------------------------------
# SCALEROW : row[j] *= beta   (j < n)  in: %rdi = row, %rcx = n, ymm13 = beta
# ---------------------------------------------------------------------------
.macro  SCALEROW
        xor     %esi, %esi
        mov     %rcx, %rdx
10:     cmp     $16, %rdx
        jl      20f
        vmulpd    (%rdi,%rsi), %ymm13, %ymm0
        vmulpd  32(%rdi,%rsi), %ymm13, %ymm1
        vmulpd  64(%rdi,%rsi), %ymm13, %ymm2
        vmulpd  96(%rdi,%rsi), %ymm13, %ymm3
        vmovupd %ymm0,   (%rdi,%rsi)
        vmovupd %ymm1, 32(%rdi,%rsi)
        vmovupd %ymm2, 64(%rdi,%rsi)
        vmovupd %ymm3, 96(%rdi,%rsi)
        add     $128, %rsi
        sub     $16, %rdx
        jmp     10b
20:     cmp     $4, %rdx
        jl      30f
        vmulpd  (%rdi,%rsi), %ymm13, %ymm0
        vmovupd %ymm0, (%rdi,%rsi)
        add     $32, %rsi
        sub     $4, %rdx
        jmp     20b
30:     test    %rdx, %rdx
        jle     40f
        vmulsd  (%rdi,%rsi), %xmm13, %xmm0
        vmovsd  %xmm0, (%rdi,%rsi)
        add     $8, %rsi
        dec     %rdx
        jmp     30b
40:
.endm

# ===========================================================================
mm2:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $128, %rsp                  # locals at -56 .. -128(%rbp)

        # ---- stash all scalar arguments ----
        mov     %rdi,  -56(%rbp)            # ni
        mov     %rsi,  -64(%rbp)            # nj
        mov     %rdx,  -72(%rbp)            # nk
        mov     %rcx,  -80(%rbp)            # nl
        mov     %r8,   -88(%rbp)            # tmp
        mov     %r9,   -96(%rbp)            # A
        mov     16(%rbp), %rax
        mov     %rax, -104(%rbp)            # B
        mov     24(%rbp), %rax
        mov     %rax, -112(%rbp)            # C
        mov     32(%rbp), %rax
        mov     %rax, -120(%rbp)            # D

        vbroadcastsd    %xmm0, %ymm12       # alpha
        vbroadcastsd    %xmm1, %ymm13       # beta

        # =================================================================
        # Phase 1:  tmp[i][:] = alpha * sum_k A[i][k] * B[k][:]
        # =================================================================
        cmpq    $0, -56(%rbp)
        jle     .Lphase2
        movq    $0, -128(%rbp)              # i = 0
.Lp1_i:
        # row = tmp + i*nj*8
        mov     -128(%rbp), %rax
        imulq   -64(%rbp), %rax
        mov     -88(%rbp), %r14
        lea     (%r14,%rax,8), %r14         # r14 = tmp row (destination)

        mov     %r14, %rdi
        mov     -64(%rbp), %rcx             # n = nj
        ZEROROW

        # k-loop state: r12 = &A[i][k], r13 = &B[k][0], r15 = k
        mov     -128(%rbp), %rax
        imulq   -72(%rbp), %rax
        mov     -96(%rbp), %r12
        lea     (%r12,%rax,8), %r12         # &A[i][0]
        mov     -104(%rbp), %r13            # &B[0][0]
        xor     %r15, %r15                  # k = 0

        mov     -64(%rbp), %rbx
        shl     $3, %rbx                    # rbx = nj*8 = B row stride (bytes)

.Lp1_k4:
        lea     4(%r15), %rax
        cmpq    -72(%rbp), %rax
        jg      .Lp1_k1
        vbroadcastsd    (%r12), %ymm4
        vbroadcastsd   8(%r12), %ymm5
        vbroadcastsd  16(%r12), %ymm6
        vbroadcastsd  24(%r12), %ymm7
        vmulpd  %ymm12, %ymm4, %ymm4        # s_t = alpha * A[i][k+t]
        vmulpd  %ymm12, %ymm5, %ymm5
        vmulpd  %ymm12, %ymm6, %ymm6
        vmulpd  %ymm12, %ymm7, %ymm7
        mov     %r13, %r8
        lea     (%r13,%rbx), %r9
        lea     (%r9,%rbx), %r10
        lea     (%r10,%rbx), %r11
        mov     %r14, %rdi
        mov     -64(%rbp), %rcx
        KERN4
        add     $32, %r12                   # A += 4 elements
        lea     (%r11,%rbx), %r13           # B += 4 rows
        add     $4, %r15
        jmp     .Lp1_k4

.Lp1_k1:
        cmpq    -72(%rbp), %r15
        jge     .Lp1_next
        vbroadcastsd    (%r12), %ymm4
        vmulpd  %ymm12, %ymm4, %ymm4
        mov     %r13, %r8
        mov     %r14, %rdi
        mov     -64(%rbp), %rcx
        KERN1
        add     $8, %r12
        add     %rbx, %r13
        inc     %r15
        jmp     .Lp1_k1

.Lp1_next:
        incq    -128(%rbp)
        mov     -128(%rbp), %rax
        cmpq    -56(%rbp), %rax
        jl      .Lp1_i

        # =================================================================
        # Phase 2:  D[i][:] = beta*D[i][:] + sum_k tmp[i][k] * C[k][:]
        # =================================================================
.Lphase2:
        cmpq    $0, -56(%rbp)
        jle     .Ldone
        movq    $0, -128(%rbp)              # i = 0
.Lp2_i:
        # row = D + i*nl*8
        mov     -128(%rbp), %rax
        imulq   -80(%rbp), %rax
        mov     -120(%rbp), %r14
        lea     (%r14,%rax,8), %r14         # r14 = D row (destination)

        mov     %r14, %rdi
        mov     -80(%rbp), %rcx             # n = nl
        SCALEROW

        # k-loop state: r12 = &tmp[i][k], r13 = &C[k][0], r15 = k, bound = nj
        mov     -128(%rbp), %rax
        imulq   -64(%rbp), %rax
        mov     -88(%rbp), %r12
        lea     (%r12,%rax,8), %r12         # &tmp[i][0]
        mov     -112(%rbp), %r13            # &C[0][0]
        xor     %r15, %r15

        mov     -80(%rbp), %rbx
        shl     $3, %rbx                    # rbx = nl*8 = C row stride (bytes)

.Lp2_k4:
        lea     4(%r15), %rax
        cmpq    -64(%rbp), %rax
        jg      .Lp2_k1
        vbroadcastsd    (%r12), %ymm4
        vbroadcastsd   8(%r12), %ymm5
        vbroadcastsd  16(%r12), %ymm6
        vbroadcastsd  24(%r12), %ymm7
        mov     %r13, %r8
        lea     (%r13,%rbx), %r9
        lea     (%r9,%rbx), %r10
        lea     (%r10,%rbx), %r11
        mov     %r14, %rdi
        mov     -80(%rbp), %rcx
        KERN4
        add     $32, %r12
        lea     (%r11,%rbx), %r13
        add     $4, %r15
        jmp     .Lp2_k4

.Lp2_k1:
        cmpq    -64(%rbp), %r15
        jge     .Lp2_next
        vbroadcastsd    (%r12), %ymm4
        mov     %r13, %r8
        mov     %r14, %rdi
        mov     -80(%rbp), %rcx
        KERN1
        add     $8, %r12
        add     %rbx, %r13
        inc     %r15
        jmp     .Lp2_k1

.Lp2_next:
        incq    -128(%rbp)
        mov     -128(%rbp), %rax
        cmpq    -56(%rbp), %rax
        jl      .Lp2_i

.Ldone:
        vzeroupper
        add     $128, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
