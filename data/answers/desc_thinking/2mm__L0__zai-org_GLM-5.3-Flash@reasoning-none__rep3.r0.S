# ---------------------------------------------------------------------------
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
#   tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]        (A: ni x nk, B: nk x nj)
#   D  [i][j] = beta * D[i][j] + sum_k tmp[i][k]*C[k][j]  (C: nj x nl, D: ni x nl)
#
# GNU assembler, AT&T syntax, x86-64 System V ABI.  Uses plain AVX only
# (256-bit floating point, no FMA/AVX2 required).  Works for any runtime
# sizes >= 1; 4-wide column panels with scalar tails.
# ---------------------------------------------------------------------------

    .text
    .globl mm2
    .type mm2, @function
    .p2align 4
mm2:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $32, %rsp                 # locals: (%rsp)=ni, 8(%rsp)=alpha, 16(%rsp)=beta

    # integer args: ni=rdi nj=rsi nk=rdx nl=rcx tmp=r8 A=r9
    # stack args (entry rsp+8/16/24; after prologue rsp+80/88/96): B, C, D
    # float args: alpha=xmm0, beta=xmm1
    movq  %rdi, %r12                # r12 = ni
    movq  %rsi, %r13                # r13 = nj
    movq  %rdx, %r14                # r14 = nk
    movq  %rcx, %r15                # r15 = nl
    movq  %r8,  %rbx                # rbx = tmp base
    movq  %r9,  %r10                # r10 = row cursor in A (A + i*nk)
    movq  %r12, (%rsp)              # save ni for part 2
    vmovsd %xmm0, 8(%rsp)           # save alpha
    vmovsd %xmm1, 16(%rsp)          # save beta

    movq  %r13, %r8
    andq  $3, %r8                   # r8 = nj % 4 (scalar tail width, part 1)
    vbroadcastsd 8(%rsp), %ymm15    # ymm15 = alpha broadcast
    movq  %rbx, %r11                # r11 = column cursor in tmp (tmp + i*nj + j)

# ================= part 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j] ========
.Lp1_i:
    movq  80(%rsp), %r9             # r9 = column cursor in B (B + j, at k = 0)
    movq  %r13, %rcx
    shrq  $2, %rcx                  # number of full 4-wide column panels
    testq %rcx, %rcx
    jz    .Lp1_tail
.Lp1_vp:                            # ---- one 4-wide panel of columns ----
    movq  %r11, %rdx                # &tmp[i][j]  (4 doubles)
    movq  %r14, %rdi                # k-loop count = nk
    movq  %r10, %rax                # &A[i][k], starting k = 0
    movq  %r9,  %rsi                # &B[k][j],  starting k = 0
    vxorpd %ymm4, %ymm4, %ymm4      # 4-lane accumulator = 0
.Lp1_vk:
    vbroadcastsd (%rax), %ymm1      # A[i][k] in all lanes
    vmulpd %ymm15, %ymm1, %ymm1     # * alpha
    vmulpd (%rsi), %ymm1, %ymm3     # * B[k][j..j+3]
    vaddpd %ymm3, %ymm4, %ymm4
    addq  $8, %rax                  # next A element
    leaq  (%rsi,%r13,8), %rsi       # B: next row, same column
    decq  %rdi
    jnz   .Lp1_vk
    vmovupd %ymm4, (%rdx)           # store tmp[i][j..j+3]
    addq  $32, %r11                 # tmp: next panel in same row
    addq  $32, %r9                  # B: next panel start (row 0)
    decq  %rcx
    jnz   .Lp1_vp
.Lp1_tail:                          # ---- remaining 1..3 columns ----
    movq  %r8, %rcx
    testq %rcx, %rcx
    jz    .Lp1_iadv
.Lp1_tc:
    movq  %r14, %rdi
    movq  %r10, %rax
    movq  %r11, %rdx
    movq  %r9,  %rsi
    vxorpd %xmm4, %xmm4, %xmm4      # scalar accumulator = 0
.Lp1_tk:
    vmovsd (%rax), %xmm1
    vmulsd %xmm15, %xmm1, %xmm1     # alpha * A[i][k]
    vmovsd (%rsi), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2      # * B[k][j]
    vaddsd %xmm2, %xmm4, %xmm4
    addq  $8, %rax
    leaq  (%rsi,%r13,8), %rsi
    decq  %rdi
    jnz   .Lp1_tk
    vmovsd %xmm4, (%rdx)            # store tmp[i][j]
    addq  $8, %r11
    addq  $8, %r9
    decq  %rcx
    jnz   .Lp1_tc
.Lp1_iadv:
    leaq  (%r10,%r14,8), %r10       # A: next row (i += 1)
    decq  %r12
    jnz   .Lp1_i

# ================= part 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j] ==
    vbroadcastsd 16(%rsp), %ymm15   # ymm15 = beta broadcast
    movq  %rbx, %r10                # r10 = row cursor in tmp (tmp + i*nj)
    movq  96(%rsp), %r11            # r11 = column cursor in D (D + i*nl + j)
    movq  (%rsp), %r12              # i-loop count = ni
    movq  %r15, %r8
    andq  $3, %r8                   # r8 = nl % 4 (scalar tail width, part 2)
.Lp2_i:
    movq  88(%rsp), %r9             # r9 = column cursor in C (C + j, at k = 0)
    movq  %r15, %rcx
    shrq  $2, %rcx                  # number of full 4-wide column panels
    testq %rcx, %rcx
    jz    .Lp2_tail
.Lp2_vp:                            # ---- one 4-wide panel of columns ----
    movq  %r11, %rdx                # &D[i][j]  (4 doubles)
    movq  %r13, %rdi                # k-loop count = nj
    movq  %r10, %rax                # &tmp[i][k], starting k = 0
    movq  %r9,  %rsi                # &C[k][j],  starting k = 0
    vmovupd (%rdx), %ymm4
    vmulpd %ymm15, %ymm4, %ymm4     # acc = beta * D[i][j..j+3]
.Lp2_vk:
    vbroadcastsd (%rax), %ymm1      # tmp[i][k] in all lanes
    vmulpd (%rsi), %ymm1, %ymm3     # * C[k][j..j+3]
    vaddpd %ymm3, %ymm4, %ymm4
    addq  $8, %rax                  # next tmp element
    leaq  (%rsi,%r15,8), %rsi       # C: next row, same column
    decq  %rdi
    jnz   .Lp2_vk
    vmovupd %ymm4, (%rdx)           # store D[i][j..j+3]
    addq  $32, %r11                 # D: next panel in same row
    addq  $32, %r9                  # C: next panel start (row 0)
    decq  %rcx
    jnz   .Lp2_vp
.Lp2_tail:                          # ---- remaining 1..3 columns ----
    movq  %r8, %rcx
    testq %rcx, %rcx
    jz    .Lp2_iadv
.Lp2_tc:
    movq  %r13, %rdi
    movq  %r10, %rax
    movq  %r11, %rdx
    movq  %r9,  %rsi
    vmovsd (%rdx), %xmm4
    vmulsd %xmm15, %xmm4, %xmm4     # acc = beta * D[i][j]
.Lp2_tk:
    vmovsd (%rax), %xmm1
    vmovsd (%rsi), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1      # tmp[i][k] * C[k][j]
    vaddsd %xmm1, %xmm4, %xmm4
    addq  $8, %rax
    leaq  (%rsi,%r15,8), %rsi
    decq  %rdi
    jnz   .Lp2_tk
    vmovsd %xmm4, (%rdx)            # store D[i][j]
    addq  $8, %r11
    addq  $8, %r9
    decq  %rcx
    jnz   .Lp2_tc
.Lp2_iadv:
    leaq  (%r10,%r13,8), %r10       # tmp: next row (i += 1)
    decq  %r12
    jnz   .Lp2_i

    vzeroupper
    addq  $32, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
