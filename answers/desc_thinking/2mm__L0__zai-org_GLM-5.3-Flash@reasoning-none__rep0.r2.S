# ============================================================================
#  mm2 — tmp = alpha * A * B ;  D = beta * D + tmp * C
#
#  void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#           double *tmp, const double *A, const double *B,
#           const double *C, double *D)
#
#  A: ni x nk   B: nk x nj   C: nj x nl   D: ni x nl   tmp: ni x nj  (row-major)
#  GNU assembler (AT&T), System V AMD64, Linux.  Uses AVX / AVX2 (no AVX-512).
#
#  Fix vs. previous version: in the PHASE-2 scalar tail the D row pointer was
#  not advanced past the full 4-column vector block boundary (it lacked the
#  `add %rsi, %rax` that the PHASE-1 tail applies to tmp).  Consequently the
#  trailing-column results were stored at columns 0..2 instead of columns
#  (nl & ~3)..nl-1, corrupting D[i][0] and leaving the true last column stale.
#  One instruction added; everything else unchanged.
#
#  Both phases use rank-blocked multiply: rows are blocked 4 at a time
#  (surplus row slots use clamped source pointers and are never stored),
#  columns are processed in vectors of 4, remaining <=3 columns per row are
#  done with scalar chains.  Accumulation order matches the C reference
#  exactly (each output adds its terms in ascending k, no FMA contraction).
#
#  Stack frame (rbp relative):
#      -8  .. -40   saved rbx, r12, r13, r14, r15     (do not touch!)
#     -48           ni
#     -56           nj
#     -64           nk
#     -72           nl
#     -80           alpha
#     -88           beta
#     -96 .. -120   row base pointers (rows i0..i0+3)
#     -128          byte length of the full 4-column blocks
#     -136          number of trailing columns (0..3)
#     -144          rows in current row block m (1..4)
# ============================================================================

        .text
        .globl  mm2
        .type   mm2, @function
        .p2align 4

#  rdi=ni rsi=nj rdx=nk rcx=nl r8=tmp r9=A  xmm0=alpha xmm1=beta
#  stack args: 16(%rbp)=B, 24(%rbp)=C, 32(%rbp)=D
mm2:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $120, %rsp              # locals live at rbp-48 .. rbp-144

        mov     16(%rbp), %rbx          # rbx = B
        mov     24(%rbp), %r12          # r12 = C
        mov     32(%rbp), %r13          # r13 = D
        mov     %rdi, -48(%rbp)         # ni
        mov     %rsi, -56(%rbp)         # nj
        mov     %rdx, -64(%rbp)         # nk
        mov     %rcx, -72(%rbp)         # nl
        vmovsd  %xmm0, -80(%rbp)        # alpha
        vmovsd  %xmm1, -88(%rbp)        # beta
        mov     %r8,  %r14              # r14 = tmp
        mov     %r9,  %r15              # r15 = A

        vmovsd  -80(%rbp), %xmm0
        vbroadcastsd %xmm0, %ymm15      # alpha in every lane
        vmovsd  -88(%rbp), %xmm0
        vbroadcastsd %xmm0, %ymm14      # beta in every lane

# ======================= PHASE 1 : tmp = alpha * A * B =======================
        mov     -56(%rbp), %rax         # nj
        shl     $3, %rax
        mov     %rax, %r9               # r9 = nj*8  (row stride in bytes)
        mov     -56(%rbp), %rax
        and     $-4, %rax
        shl     $3, %rax
        mov     %rax, -128(%rbp)        # bytes covered by full 4-column blocks
        mov     -56(%rbp), %rax
        and     $3, %rax
        mov     %rax, -136(%rbp)        # leftover column count
        xor     %edi, %edi              # i0 = 0

.Lp1_block:
        mov     -48(%rbp), %rax         # ni
        cmp     %rax, %rdi
        jae     .Lp1_done
        sub     %rdi, %rax              # rows left
        cmp     $4, %rax
        jle     1f
        mov     $4, %rax
1:      mov     %rax, -144(%rbp)        # m = min(4, rows left)
        mov     -144(%rbp), %rdx        # rdx = m

        # tmp store bases for the four rows: tmp + (i0+r)*nj*8
        mov     %rdi, %rax
        imul    %r9, %rax
        add     %r14, %rax
        mov     %rax, -96(%rbp)
        add     %r9, %rax
        mov     %rax, -104(%rbp)
        add     %r9, %rax
        mov     %rax, -112(%rbp)
        add     %r9, %rax
        mov     %rax, -120(%rbp)

        # A row pointers (r8,r10,rcx,rax), clamped to i0+m-1 so that
        # garbage accumulators of unused rows never fault on loads
        mov     %rdi, %rax
        imul    -64(%rbp), %rax         # i0*nk
        shl     $3, %rax
        add     %r15, %rax
        mov     %rax, %r8
        lea     1(%rdi), %rax
        cmp     $2, %rdx
        jge     1f
        lea     -1(%rdi,%rdx,1), %rax
1:      imul    -64(%rbp), %rax
        shl     $3, %rax
        add     %r15, %rax
        mov     %rax, %r10
        lea     2(%rdi), %rax
        cmp     $3, %rdx
        jge     1f
        lea     -1(%rdi,%rdx,1), %rax
1:      imul    -64(%rbp), %rax
        shl     $3, %rax
        add     %r15, %rax
        mov     %rax, %rcx
        lea     3(%rdi), %rax
        cmp     $4, %rdx
        jge     1f
        lea     -1(%rdi,%rdx,1), %rax
1:      imul    -64(%rbp), %rax
        shl     $3, %rax
        add     %r15, %rax              # rax = aP3 (clamped)

        xor     %esi, %esi              # rsi = jb8 (column byte offset)
.Lp1_jb:
        cmp     -128(%rbp), %rsi
        jae     .Lp1_tail
        lea     (%rbx,%rsi,1), %rdx     # B + jb8
        xor     %r11d, %r11d            # k = 0
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        .p2align 4
.Lp1_k:
        vmovupd (%rdx), %ymm13          # B[k][jb .. jb+3]
        vmovsd  (%r8,%r11,8), %xmm0
        vbroadcastsd %xmm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0    # alpha * A[i0][k]
        vmulpd  %ymm13, %ymm0, %ymm0    #       * B[k][j..j+3]
        vaddpd  %ymm0, %ymm4, %ymm4
        vmovsd  (%r10,%r11,8), %xmm1
        vbroadcastsd %xmm1, %ymm1
        vmulpd  %ymm15, %ymm1, %ymm1
        vmulpd  %ymm13, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm5, %ymm5
        vmovsd  (%rcx,%r11,8), %xmm2
        vbroadcastsd %xmm2, %ymm2
        vmulpd  %ymm15, %ymm2, %ymm2
        vmulpd  %ymm13, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm6, %ymm6
        vmovsd  (%rax,%r11,8), %xmm3
        vbroadcastsd %xmm3, %ymm3
        vmulpd  %ymm15, %ymm3, %ymm3
        vmulpd  %ymm13, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm7, %ymm7
        add     %r9, %rdx
        inc     %r11
        cmp     -64(%rbp), %r11         # k < nk ?
        jl      .Lp1_k

        # store accumulators, guarded by m
        mov     -96(%rbp), %rdx
        vmovupd %ymm4, (%rdx,%rsi,1)
        cmpq    $2, -144(%rbp)
        jl      1f
        mov     -104(%rbp), %rdx
        vmovupd %ymm5, (%rdx,%rsi,1)
1:      cmpq    $3, -144(%rbp)
        jl      1f
        mov     -112(%rbp), %rdx
        vmovupd %ymm6, (%rdx,%rsi,1)
1:      cmpq    $4, -144(%rbp)
        jl      1f
        mov     -120(%rbp), %rdx
        vmovupd %ymm7, (%rdx,%rsi,1)
1:      add     $32, %rsi
        jmp     .Lp1_jb

# ---- scalar chains for the (at most 3) trailing columns ---------------------
.Lp1_tail:
        xor     %r11d, %r11d            # r = 0
.Lp1_tr:
        cmp     -144(%rbp), %r11        # r < m ?
        jge     .Lp1_tdone
        mov     %rdi, %rax              # A row i0+r
        add     %r11, %rax
        imul    -64(%rbp), %rax
        shl     $3, %rax
        add     %r15, %rax
        mov     %rdi, %rcx              # tmp row i0+r, at the column boundary
        add     %r11, %rcx
        imul    %r9, %rcx
        add     %r14, %rcx
        add     %rsi, %rcx              # advance to first trailing column
        xor     %r10d, %r10d            # jt = 0
.Lp1_tjt:
        cmp     -136(%rbp), %r10        # jt < leftover columns ?
        jge     .Lp1_tnext
        vxorpd  %xmm3, %xmm3, %xmm3     # s = 0.0
        xor     %r8d, %r8d              # k = 0
        lea     (%rbx,%rsi,1), %rdx     # B + boundary
        lea     (%rdx,%r10,8), %rdx     # + jt*8
.Lp1_tk:
        vmovsd  (%rax,%r8,8), %xmm0     # A[i][k]
        vmulsd  -80(%rbp), %xmm0, %xmm0 #  * alpha
        vmovsd  (%rdx), %xmm1           # B[k][col]
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm3, %xmm3
        add     %r9, %rdx
        inc     %r8
        cmp     -64(%rbp), %r8
        jl      .Lp1_tk
        vmovsd  %xmm3, (%rcx)
        add     $8, %rcx
        inc     %r10
        jmp     .Lp1_tjt
.Lp1_tnext:
        inc     %r11
        jmp     .Lp1_tr
.Lp1_tdone:
        add     -144(%rbp), %rdi        # i0 += m
        jmp     .Lp1_block

.Lp1_done:
# ======================= PHASE 2 : D = beta*D + tmp*C ========================
        mov     -72(%rbp), %rax         # nl
        shl     $3, %rax
        mov     %rax, %r9               # r9 = nl*8
        mov     -72(%rbp), %rax
        and     $-4, %rax
        shl     $3, %rax
        mov     %rax, -128(%rbp)
        mov     -72(%rbp), %rax
        and     $3, %rax
        mov     %rax, -136(%rbp)
        xor     %edi, %edi              # i0 = 0

.Lp2_block:
        mov     -48(%rbp), %rax         # ni
        cmp     %rax, %rdi
        jae     .Lp2_done
        sub     %rdi, %rax
        cmp     $4, %rax
        jle     1f
        mov     $4, %rax
1:      mov     %rax, -144(%rbp)        # m
        mov     -144(%rbp), %rdx

        # D row pointers (read bases), clamped to i0+m-1
        mov     %rdi, %rax
        imul    %r9, %rax
        add     %r13, %rax
        mov     %rax, -96(%rbp)
        lea     1(%rdi), %rax
        cmp     $2, %rdx
        jge     1f
        lea     -1(%rdi,%rdx,1), %rax
1:      imul    %r9, %rax
        add     %r13, %rax
        mov     %rax, -104(%rbp)
        lea     2(%rdi), %rax
        cmp     $3, %rdx
        jge     1f
        lea     -1(%rdi,%rdx,1), %rax
1:      imul    %r9, %rax
        add     %r13, %rax
        mov     %rax, -112(%rbp)
        lea     3(%rdi), %rax
        cmp     $4, %rdx
        jge     1f
        lea     -1(%rdi,%rdx,1), %rax
1:      imul    %r9, %rax
        add     %r13, %rax
        mov     %rax, -120(%rbp)

        # tmp row pointers (read bases), clamped -> r8,r10,rcx,rax
        mov     %rdi, %rax
        imul    -56(%rbp), %rax         # i0*nj
        shl     $3, %rax
        add     %r14, %rax
        mov     %rax, %r8
        lea     1(%rdi), %rax
        cmp     $2, %rdx
        jge     1f
        lea     -1(%rdi,%rdx,1), %rax
1:      imul    -56(%rbp), %rax
        shl     $3, %rax
        add     %r14, %rax
        mov     %rax, %r10
        lea     2(%rdi), %rax
        cmp     $3, %rdx
        jge     1f
        lea     -1(%rdi,%rdx,1), %rax
1:      imul    -56(%rbp), %rax
        shl     $3, %rax
        add     %r14, %rax
        mov     %rax, %rcx
        lea     3(%rdi), %rax
        cmp     $4, %rdx
        jge     1f
        lea     -1(%rdi,%rdx,1), %rax
1:      imul    -56(%rbp), %rax
        shl     $3, %rax
        add     %r14, %rax              # rax = tP3 (clamped)

        xor     %esi, %esi              # jb8
.Lp2_jb:
        cmp     -128(%rbp), %rsi
        jae     .Lp2_tail
        # accumulator = beta * D[row][jb..jb+3]
        mov     -96(%rbp), %rdx
        vmovupd (%rdx,%rsi,1), %ymm4
        vmulpd  %ymm14, %ymm4, %ymm4
        mov     -104(%rbp), %rdx
        vmovupd (%rdx,%rsi,1), %ymm5
        vmulpd  %ymm14, %ymm5, %ymm5
        mov     -112(%rbp), %rdx
        vmovupd (%rdx,%rsi,1), %ymm6
        vmulpd  %ymm14, %ymm6, %ymm6
        mov     -120(%rbp), %rdx
        vmovupd (%rdx,%rsi,1), %ymm7
        vmulpd  %ymm14, %ymm7, %ymm7
        lea     (%r12,%rsi,1), %rdx     # C + jb8
        xor     %r11d, %r11d            # k = 0
        .p2align 4
.Lp2_k:
        vmovupd (%rdx), %ymm13          # C[k][jb .. jb+3]
        vmovsd  (%r8,%r11,8), %xmm0
        vbroadcastsd %xmm0, %ymm0       # tmp[i0][k]
        vmulpd  %ymm13, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        vmovsd  (%r10,%r11,8), %xmm1
        vbroadcastsd %xmm1, %ymm1
        vmulpd  %ymm13, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm5, %ymm5
        vmovsd  (%rcx,%r11,8), %xmm2
        vbroadcastsd %xmm2, %ymm2
        vmulpd  %ymm13, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm6, %ymm6
        vmovsd  (%rax,%r11,8), %xmm3
        vbroadcastsd %xmm3, %ymm3
        vmulpd  %ymm13, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm7, %ymm7
        add     %r9, %rdx
        inc     %r11
        cmp     -56(%rbp), %r11         # k < nj ?
        jl      .Lp2_k

        # store, guarded by m
        mov     -96(%rbp), %rdx
        vmovupd %ymm4, (%rdx,%rsi,1)
        cmpq    $2, -144(%rbp)
        jl      1f
        mov     -104(%rbp), %rdx
        vmovupd %ymm5, (%rdx,%rsi,1)
1:      cmpq    $3, -144(%rbp)
        jl      1f
        mov     -112(%rbp), %rdx
        vmovupd %ymm6, (%rdx,%rsi,1)
1:      cmpq    $4, -144(%rbp)
        jl      1f
        mov     -120(%rbp), %rdx
        vmovupd %ymm7, (%rdx,%rsi,1)
1:      add     $32, %rsi
        jmp     .Lp2_jb

# ---- scalar chains for the trailing columns ---------------------------------
.Lp2_tail:
        xor     %r11d, %r11d
.Lp2_tr:
        cmp     -144(%rbp), %r11
        jge     .Lp2_tdone
        mov     %rdi, %rcx              # tmp row i0+r
        add     %r11, %rcx
        imul    -56(%rbp), %rcx
        shl     $3, %rcx
        add     %r14, %rcx
        mov     %rdi, %rax              # D row i0+r, at the column boundary
        add     %r11, %rax
        imul    %r9, %rax
        add     %r13, %rax
        add     %rsi, %rax              # advance to first trailing column  (FIX)
        xor     %r10d, %r10d
.Lp2_tjt:
        cmp     -136(%rbp), %r10
        jge     .Lp2_tnext
        vmovsd  (%rax,%r10,8), %xmm3        # D[i][col]
        vmulsd  -88(%rbp), %xmm3, %xmm3     #  * beta (exactly once)
        lea     (%r12,%rsi,1), %rdx         # C + boundary
        lea     (%rdx,%r10,8), %rdx         # + jt*8
        xor     %r8d, %r8d                  # k = 0
.Lp2_tk:
        vmovsd  (%rcx,%r8,8), %xmm0         # tmp[i][k]
        vmovsd  (%rdx), %xmm1               # C[k][col]
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm3, %xmm3
        add     %r9, %rdx
        inc     %r8
        cmp     -56(%rbp), %r8
        jl      .Lp2_tk
        vmovsd  %xmm3, (%rax,%r10,8)
        inc     %r10
        jmp     .Lp2_tjt
.Lp2_tnext:
        inc     %r11
        jmp     .Lp2_tr
.Lp2_tdone:
        add     -144(%rbp), %rdi        # i0 += m
        jmp     .Lp2_block

.Lp2_done:
        vzeroupper
        lea     -40(%rbp), %rsp         # point at saved %r15
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   mm2, .-mm2
