###############################################################################
#
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Computes:
#   tmp = alpha * (A * B)        A: ni x nk,  B: nk x nj,  tmp: ni x nj
#   D   = beta  * D + tmp * C    C: nj x nl,  D: ni x nl
#
# All matrices are row-major.  tmp is used as scratch space (it ends up
# holding alpha*(A*B)).  D is updated in place.
#
# Method (per row i of A):
#   Phase 1: tmp_row = (alpha*A[i][0]) * B[0][:], then for k=1..nk-1
#            tmp_row[j] += (alpha*A[i][k]) * B[k][j]   (saxpy form)
#   Phase 2: D_row *= beta, then for j=0..nj-1
#            D_row[l] += tmp_row[j] * C[j][l]          (saxpy form)
#
# Only SSE2/AVX (VEX-encoded) instructions are used; no AVX-512, no FMA.
#
# Registers:
#   rdi = rows left, r8 = tmp row, r9 = A element walk, r10 = D row
#   r11 = B row walk, r12 = B base, r13 = C base, r14 = nk, r15 = nj, rbx = nl
#   ymm14 = alpha, ymm15 = beta, ymm4 = broadcast factor, ymm1/ymm2 = scratch
###############################################################################

    .text
    .globl  mm2
    .p2align 4
    .type   mm2, @function
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp                 # scratch slots + 16-byte alignment

    # Integer args:  rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=tmp  r9=A
    # Stack args:    16(%rbp)=B   24(%rbp)=C   32(%rbp)=D
    # FP args:       xmm0=alpha   xmm1=beta

    vmovsd  %xmm0, (%rsp)             # stash alpha, beta; broadcast them
    vmovsd  %xmm1, 8(%rsp)
    vbroadcastsd (%rsp), %ymm14       # ymm14 = alpha in all lanes
    vbroadcastsd 8(%rsp), %ymm15      # ymm15 = beta  in all lanes

    movq    %rsi, %r15                # r15 = nj
    movq    %rdx, %r14                # r14 = nk
    movq    %rcx, %rbx                # rbx = nl
    movq    16(%rbp), %r12            # r12 = B base
    movq    24(%rbp), %r13            # r13 = C base
    movq    32(%rbp), %r10            # r10 = D current row

.Lrow_loop:                           # r9 = A row, r8 = tmp row, r10 = D row
    ##########################################################################
    # Phase 1: tmp row = alpha * (A row x B)
    ##########################################################################

    # fac = alpha * A[i][0], broadcast (also walks r9 to A[i][1])
    vbroadcastsd (%r9), %ymm4
    vmulpd  %ymm14, %ymm4, %ymm4
    addq    $8, %r9                   # (== next row already, if nk == 1)

    # tmp row = fac * B[0][:]
    movq    %r8,  %rax
    movq    %r12, %rdx
    movq    %r15, %rsi
.L1in_vec:
    cmpq    $4, %rsi
    jb      .L1in_scl
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1
    vmovupd %ymm1, (%rax)
    addq    $32, %rax
    addq    $32, %rdx
    subq    $4, %rsi
    jmp     .L1in_vec
.L1in_scl:
    testq   %rsi, %rsi
    jz      .L1in_end
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    addq    $8, %rax
    addq    $8, %rdx
    decq    %rsi
    jmp     .L1in_scl
.L1in_end:

    # k = 1 .. nk-1 (r9 walks A, r11 walks B rows, both end on next row)
    movq    %r14, %rcx                # rcx = nk
    decq    %rcx
    jz      .L1k_end                  # nk == 1: only the k=0 pass
    leaq    (%r12,%r15,8), %r11       # r11 = B row 1
.L1k:
    vbroadcastsd (%r9), %ymm4
    vmulpd  %ymm14, %ymm4, %ymm4      # fac = alpha * A[i][k]
    addq    $8, %r9

    # tmp row += fac * B[k][:]
    movq    %r8,  %rax
    movq    %r11, %rdx
    movq    %r15, %rsi
.L1ax_vec:
    cmpq    $4, %rsi
    jb      .L1ax_scl
    vmovupd (%rax), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rax)
    addq    $32, %rax
    addq    $32, %rdx
    subq    $4, %rsi
    jmp     .L1ax_vec
.L1ax_scl:
    testq   %rsi, %rsi
    jz      .L1ax_end
    vmovsd  (%rax), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    addq    $8, %rax
    addq    $8, %rdx
    decq    %rsi
    jmp     .L1ax_scl
.L1ax_end:
    leaq    (%r11,%r15,8), %r11       # B next row
    decq    %rcx
    jnz     .L1k
.L1k_end:

    ##########################################################################
    # Phase 2: D row = beta * D row + (tmp row) x C
    ##########################################################################

    # D row *= beta
    movq    %r10, %rax
    movq    %rbx, %rsi
.L2sc_vec:
    cmpq    $4, %rsi
    jb      .L2sc_scl
    vmovupd (%rax), %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm1, (%rax)
    addq    $32, %rax
    subq    $4, %rsi
    jmp     .L2sc_vec
.L2sc_scl:
    testq   %rsi, %rsi
    jz      .L2sc_end
    vmovsd  (%rax), %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    addq    $8, %rax
    decq    %rsi
    jmp     .L2sc_scl
.L2sc_end:

    # D row += tmp[j] * C[j][:] for j = 0 .. nj-1 (rdx walks rows of C)
    xorl    %ecx, %ecx
    movq    %r13, %rdx
.L2acc:
    vbroadcastsd (%r8,%rcx,8), %ymm4  # fac = tmp_row[j]
    movq    %r10, %rax
    movq    %rbx, %rsi
.L2in_vec:
    cmpq    $4, %rsi
    jb      .L2in_scl
    vmovupd (%rax), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rax)
    addq    $32, %rax
    addq    $32, %rdx
    subq    $4, %rsi
    jmp     .L2in_vec
.L2in_scl:
    testq   %rsi, %rsi
    jz      .L2in_end
    vmovsd  (%rax), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    addq    $8, %rax
    addq    $8, %rdx
    decq    %rsi
    jmp     .L2in_scl
.L2in_end:
    incq    %rcx
    cmpq    %r15, %rcx
    jb      .L2acc

    leaq    (%r8,%r15,8), %r8         # tmp next row
    leaq    (%r10,%rbx,8), %r10       # D next row
    decq    %rdi
    jnz     .Lrow_loop

    vzeroupper
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
