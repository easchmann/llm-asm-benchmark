# mm2 — GNU as, AT&T syntax, x86-64 System V
#
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
# Phase 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
# Phase 2: D[i][j]  = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
#
# Vectorized along the contiguous j axis with ymm (4 doubles), scalar tail
# for the last (nj mod 4) / (nl mod 4) columns. Unaligned loads/stores only.
#
# NOTE: the vector/tail loop bounds (rdx) are recomputed at every loop head,
# because the k-loops clobber rdx (r13/r15 hold nj/nl persistently).  The
# previous version reused the stale bound and skipped whole rows.

    .text
    .globl mm2

mm2:
    # Stack args (System V): return addr at [rsp], B at [rsp+8], C at
    # [rsp+16], D at [rsp+24].  Load them before pushing.
    movq    8(%rsp),  %r10          # r10 = B
    movq    16(%rsp), %r11          # r11 = C

    pushq   %rbp
    pushq   %rbx                    # save caller rbx before using it
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                # rsp now 16-byte aligned

    # Persistent registers:
    #   r12 = ni, r13 = nj, r14 = nk, r15 = nl
    #   rbx = D, r8 = tmp, r9 = A, r10 = B, r11 = C
    # Free scratch: rax, rcx, rdx, rsi, rdi, rbp
    movq    %rdi, %r12              # ni
    movq    %rsi, %r13              # nj
    movq    %rdx, %r14              # nk
    movq    %rcx, %r15              # nl
    movq    80(%rsp), %rbx          # D  (entry rsp+24, now +56 bytes lower)

    vbroadcastsd %xmm0, %ymm0        # ymm0 = alpha in all lanes
    vbroadcastsd %xmm1, %ymm1        # ymm1 = beta  in all lanes

# ---------------------------------------------------------------------
# Phase 1: tmp = alpha * (A * B)
# ---------------------------------------------------------------------
    xorl    %edi, %edi              # i = 0

.Lp1_i:
    cmpq    %r12, %rdi
    jae     .Lp1_done

    # rsi = tmp row base  = tmp + 8*i*nj
    movq    %rdi, %rax
    imulq   %r13, %rax
    leaq    (%r8,%rax,8), %rsi

    # rbp = A row base    = A   + 8*i*nk
    movq    %rdi, %rax
    imulq   %r14, %rax
    leaq    (%r9,%rax,8), %rbp

    xorl    %ecx, %ecx              # rcx = j byte offset (step 32)

.Lp1_j:
    # recompute vector bound each time: rdx = (nj & ~3) * 8 bytes
    movq    %r13, %rdx
    andq    $-4, %rdx
    shlq    $3, %rdx
    cmpq    %rdx, %rcx
    jae     .Lp1_tail

    vxorpd  %ymm2, %ymm2, %ymm2     # acc = 0
    movq    %r10, %rax              # rax walks B row k base
    xorl    %edx, %edx              # k = 0
.Lp1_k:
    vbroadcastsd (%rbp,%rdx,8), %ymm3     # a    = A[i][k]
    vmovupd (%rax,%rcx), %ymm4            # b    = B[k][j .. j+3]
    vfmadd231pd %ymm3, %ymm4, %ymm2       # acc += a*b
    leaq    (%rax,%r13,8), %rax           # next B row
    incq    %rdx
    cmpq    %r14, %rdx
    jb      .Lp1_k

    vmulpd  %ymm0, %ymm2, %ymm2     # apply alpha
    vmovupd %ymm2, (%rsi,%rcx)      # tmp[i][j .. j+3]
    addq    $32, %rcx
    jmp     .Lp1_j

.Lp1_tail:
    # scalar columns jt = NvT .. nj-1; rcx = jt*8 continues
.Lp1_t:
    # recompute scalar bound each time: rdx = 8*nj
    movq    %r13, %rdx
    shlq    $3, %rdx
    cmpq    %rdx, %rcx
    jae     .Lp1_next

    vxorpd  %xmm5, %xmm5, %xmm5     # acc = 0
    movq    %r10, %rax
    addq    %rcx, %rax              # rax walks B row k, column jt
    xorl    %edx, %edx              # k = 0
.Lp1_st:
    movsd   (%rbp,%rdx,8), %xmm3    # A[i][k]
    movsd   (%rax), %xmm4           # B[k][jt]
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm5
    leaq    (%rax,%r13,8), %rax
    incq    %rdx
    cmpq    %r14, %rdx
    jb      .Lp1_st

    mulsd   %xmm0, %xmm5            # * alpha
    movsd   %xmm5, (%rsi,%rcx)      # tmp[i][jt]
    addq    $8, %rcx
    jmp     .Lp1_t

.Lp1_next:
    incq    %rdi
    jmp     .Lp1_i

.Lp1_done:

# ---------------------------------------------------------------------
# Phase 2: D = beta*D + tmp * C
# ---------------------------------------------------------------------
    xorl    %edi, %edi              # i = 0

.Lp2_i:
    cmpq    %r12, %rdi
    jae     .Ldone

    # rsi = tmp row base = tmp + 8*i*nj
    movq    %rdi, %rax
    imulq   %r13, %rax
    leaq    (%r8,%rax,8), %rsi

    # rbp = D row base   = D   + 8*i*nl
    movq    %rdi, %rax
    imulq   %r15, %rax
    leaq    (%rbx,%rax,8), %rbp

    xorl    %ecx, %ecx              # rcx = j byte offset (step 32)

.Lp2_j:
    # recompute vector bound each time: rdx = (nl & ~3) * 8 bytes
    movq    %r15, %rdx
    andq    $-4, %rdx
    shlq    $3, %rdx
    cmpq    %rdx, %rcx
    jae     .Lp2_tail

    vmovupd (%rbp,%rcx), %ymm2      # load D[i][j .. j+3]
    vmulpd  %ymm1, %ymm2, %ymm2     # * beta  (initial accumulator)
    movq    %r11, %rax              # rax walks C row k base
    xorl    %edx, %edx              # k = 0
.Lp2_k:
    vbroadcastsd (%rsi,%rdx,8), %ymm3     # t    = tmp[i][k]
    vmovupd (%rax,%rcx), %ymm4            # c    = C[k][j .. j+3]
    vfmadd231pd %ymm3, %ymm4, %ymm2       # acc += t*c
    leaq    (%rax,%r15,8), %rax           # next C row
    incq    %rdx
    cmpq    %r13, %rdx
    jb      .Lp2_k

    vmovupd %ymm2, (%rbp,%rcx)      # store updated D[i][j .. j+3]
    addq    $32, %rcx
    jmp     .Lp2_j

.Lp2_tail:
    # scalar columns jt = NvD .. nl-1; rcx = jt*8 continues
.Lp2_t:
    # recompute scalar bound each time: rdx = 8*nl
    movq    %r15, %rdx
    shlq    $3, %rdx
    cmpq    %rdx, %rcx
    jae     .Lp2_next

    movsd   (%rbp,%rcx), %xmm5      # D[i][jt]
    mulsd   %xmm1, %xmm5            # * beta
    movq    %r11, %rax
    addq    %rcx, %rax              # rax walks C row k, column jt
    xorl    %edx, %edx              # k = 0
.Lp2_st:
    movsd   (%rsi,%rdx,8), %xmm3    # tmp[i][k]
    movsd   (%rax), %xmm4           # C[k][jt]
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm5
    leaq    (%rax,%r15,8), %rax
    incq    %rdx
    cmpq    %r13, %rdx
    jb      .Lp2_st

    movsd   %xmm5, (%rbp,%rcx)      # D[i][jt]
    addq    $8, %rcx
    jmp     .Lp2_t

.Lp2_next:
    incq    %rdi
    jmp     .Lp2_i

.Ldone:
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm2, . - mm2
