# mm2 -- tmp = alpha * A * B ;  D = beta * D + tmp * C
#
# A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj (row-major)
#
# System V AMD64: ni=rdi, nj=rsi, nk=rdx, nl=rcx, tmp=r8, A=r9,
#                 alpha=xmm0, beta=xmm1, stack: B, C, D
# Uses AVX/AVX2. No AVX-512.

    .text
    .globl mm2
    .type  mm2, @function
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq 56(%rsp), %r10         # B
    movq 64(%rsp), %r11         # C
    movq 72(%rsp), %r12         # D

    vbroadcastsd %xmm1, %ymm3   # ymm3 = beta broadcast (kept throughout)

    movq %rdi, %rbx             # rbx = ni (row counter, phase 1)
    movq %r8,  %r13             # r13 = tmp base
    movq %r9,  %r14             # r14 = A row ptr
    movq %rsi, %r9
    andq $-4,  %r9              # r9 = nj & -4 (vector part length)

/* ---------------- Phase 1: tmp = alpha * A * B ---------------- */
.Lp1_row:
    movq %r10, %r15             # r15 = B row 0 for this i
    # ---- zero tmp row (contents undefined) ----
    xorl %eax, %eax
    cmpq %r9, %rax
    jae .Lp1_ztail
.Lp1_zvec:
    vxorpd %ymm4, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    addq $4, %rax
    cmpq %r9, %rax
    jb .Lp1_zvec
.Lp1_ztail:
    cmpq %rsi, %rax
    jae .Lp1_zdone
    vxorpd %xmm6, %xmm6, %xmm6
.Lp1_zs:
    vmovsd %xmm6, (%r13,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jb .Lp1_zs
.Lp1_zdone:
    movq %rdx, %rbp             # rbp = nk (k loop counter)
.Lp1_k:
    vmovsd (%r14), %xmm5        # xmm5 = A[i][k]
    vmulsd %xmm0, %xmm5, %xmm5  # s = alpha * A[i][k]
    vbroadcastsd %xmm5, %ymm2   # ymm2 = broadcast s
    xorl %eax, %eax
    cmpq %r9, %rax
    jae .Lp1_jtail
.Lp1_jvec:
    vmulpd (%r15,%rax,8), %ymm2, %ymm4    # s * B[k][j..j+3]
    vaddpd (%r13,%rax,8), %ymm4, %ymm4    # + tmp[i][j..j+3]
    vmovupd %ymm4, (%r13,%rax,8)
    addq $4, %rax
    cmpq %r9, %rax
    jb .Lp1_jvec
.Lp1_jtail:
    cmpq %rsi, %rax             # skip tail if nj is a multiple of 4
    jae .Lp1_knext
.Lp1_jtail_loop:
    vmulsd (%r15,%rax,8), %xmm5, %xmm4    # s * B[k][j]
    vaddsd (%r13,%rax,8), %xmm4, %xmm4    # + tmp[i][j]
    vmovsd %xmm4, (%r13,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jb .Lp1_jtail_loop
.Lp1_knext:
    addq $8, %r14               # next A[i][k] (elements of A are contiguous)
    leaq (%r15,%rsi,8), %r15    # next B row (row stride is nj, not nk)
    decq %rbp
    jnz .Lp1_k
    leaq (%r13,%rsi,8), %r13    # next tmp row
    decq %rbx
    jnz .Lp1_row

/* ---------------- Phase 2: D = beta * D + tmp * C ---------------- */
    movq %rdi, %rbx             # rbx was 0 after phase 1: reload ni
    movq %rcx, %r9
    andq $-4,  %r9              # r9 = nl & -4
    movq %r8,  %r13             # r13 = tmp row ptr (restart at row 0)
    movq %r12, %r14             # r14 = D row ptr
.Lp2_row:
    # ---- D row *= beta ----
    xorl %eax, %eax
    cmpq %r9, %rax
    jae .Lp2_stail
.Lp2_svec:
    vmulpd (%r14,%rax,8), %ymm3, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    cmpq %r9, %rax
    jb .Lp2_svec
.Lp2_stail:
    cmpq %rcx, %rax
    jae .Lp2_snext
.Lp2_ss:
    vmulsd (%r14,%rax,8), %xmm1, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    incq %rax
    cmpq %rcx, %rax
    jb .Lp2_ss
.Lp2_snext:
    movq %r13, %r10             # r10 = &tmp[i][0]
    movq %r11, %r15             # r15 = C row ptr (row 0)
    movq %rsi, %rbp             # rbp = nj (j loop counter)
.Lp2_j:
    vmovsd (%r10), %xmm5        # xmm5 = tmp[i][j]
    addq $8, %r10
    vbroadcastsd %xmm5, %ymm2
    xorl %eax, %eax
    cmpq %r9, %rax
    jae .Lp2_dtail
.Lp2_dvec:
    vmulpd (%r15,%rax,8), %ymm2, %ymm4    # tmp[i][j] * C[j][l..l+3]
    vaddpd (%r14,%rax,8), %ymm4, %ymm4    # + D[i][l..l+3]
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    cmpq %r9, %rax
    jb .Lp2_dvec
.Lp2_dtail:
    cmpq %rcx, %rax             # skip tail if nl is a multiple of 4
    jae .Lp2_dnext
.Lp2_dtail_loop:
    vmulsd (%r15,%rax,8), %xmm2, %xmm4    # tmp[i][j] * C[j][l]
    vaddsd (%r14,%rax,8), %xmm4, %xmm4    # + D[i][l]
    vmovsd %xmm4, (%r14,%rax,8)
    incq %rax
    cmpq %rcx, %rax
    jb .Lp2_dtail_loop
.Lp2_dnext:
    leaq (%r15,%rcx,8), %r15    # next C row
    decq %rbp
    jnz .Lp2_j
    leaq (%r14,%rcx,8), %r14    # next D row
    leaq (%r13,%rsi,8), %r13    # next tmp row
    decq %rbx
    jnz .Lp2_row

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm2, .-mm2
