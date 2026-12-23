# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
# D[i][j]   = beta * D[i][j] + sum_k tmp[i][k]*C[k][j]

    .text
    .globl mm2
    .type mm2, @function
    .p2align 4
mm2:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Stack pointers: args 7,8,9 (B, C, D) on the stack
    movq 56(%rsp), %r10          # B
    movq 64(%rsp), %r11          # C
    movq 72(%rsp), %r12          # D

    # ------------------------- Phase 1: tmp = alpha * A * B -------------------------
    movq %r9, %r14               # r14 -> row 0 of A
    movq %r8, %r13               # r13 -> row 0 of tmp
    movq %rsi, %r9
    andq $-4, %r9                # r9 = nj & -4 (vector length of tmp/B rows)
    movq %rdi, %rbx              # rbx = ni (row counter)

    .p2align 4
.Lp1_row:
    # ---- zero the whole tmp row ----
    vpxor %ymm4, %ymm4, %ymm4
    xorl %eax, %eax
    cmpq %r9, %rax
    jae .Lp1_zt
.Lp1_zv:
    vmovupd %ymm4, (%r13,%rax,8)
    addq $4, %rax
    cmpq %r9, %rax
    jb .Lp1_zv
.Lp1_zt:
    cmpq %rsi, %rax
    jae .Lp1_zd
.Lp1_zs:
    vmovsd %xmm4, (%r13,%rax,8)  # low 64 bits of xmm4 are zero
    incq %rax
    cmpq %rsi, %rax
    jb .Lp1_zs
.Lp1_zd:
    # ---- accumulate over k ----
    xorl %ebp, %ebp              # k = 0
    movq %r10, %r15              # r15 -> row 0 of B
.Lp1_k:
    # s = alpha * A[i][k]
    vmulsd (%r14,%rbp,8), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2    # ymm2 = s in all lanes
    xorl %eax, %eax              # j = 0
    cmpq %r9, %rax
    jae .Lp1_kt
.Lp1_kv:
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd (%r13,%rax,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    addq $4, %rax
    cmpq %r9, %rax
    jb .Lp1_kv
.Lp1_kt:
    cmpq %rsi, %rax
    jae .Lp1_kd
.Lp1_ks:
    vmovsd (%r15,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vmovsd (%r13,%rax,8), %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r13,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jb .Lp1_ks
.Lp1_kd:
    leaq (%r15,%rsi,8), %r15     # B row += 8*nj
    incq %rbp
    cmpq %rdx, %rbp              # k < nk ?
    jb .Lp1_k
    leaq (%r13,%rsi,8), %r13     # tmp row += 8*nj
    leaq (%r14,%rdx,8), %r14     # A row += 8*nk
    decq %rbx
    jne .Lp1_row

    # ------------------------- Phase 2: D = beta*D + tmp*C -------------------------
    movq %r8, %r13               # r13 -> row 0 of tmp
    movq %r12, %r14              # r14 -> row 0 of D
    movq %rcx, %r9
    andq $-4, %r9                # r9 = nl & -4 (vector length of C/D rows)
    movq %rdi, %rbx              # rbx = ni (row counter)
    vbroadcastsd %xmm1, %ymm3    # ymm3 = beta broadcast

    .p2align 4
.Lp2_row:
    # ---- scale the D row by beta ----
    xorl %eax, %eax
    cmpq %r9, %rax
    jae .Lp2_st
.Lp2_sv:
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    cmpq %r9, %rax
    jb .Lp2_sv
.Lp2_st:
    cmpq %rcx, %rax
    jae .Lp2_sd
.Lp2_ss:
    vmulsd (%r14,%rax,8), %xmm1, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    incq %rax
    cmpq %rcx, %rax
    jb .Lp2_ss
.Lp2_sd:
    # ---- accumulate over j ----
    xorl %ebp, %ebp              # j = 0
    movq %r11, %r15              # r15 -> row 0 of C
.Lp2_j:
    vbroadcastsd (%r13,%rbp,8), %ymm2   # ymm2 = tmp[i][j]
    xorl %eax, %eax              # l = 0
    cmpq %r9, %rax
    jae .Lp2_jt
.Lp2_jv:
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd (%r14,%rax,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    addq $4, %rax
    cmpq %r9, %rax
    jb .Lp2_jv
.Lp2_jt:
    cmpq %rcx, %rax
    jae .Lp2_jd
.Lp2_js:
    vmovsd (%r15,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vmovsd (%r14,%rax,8), %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r14,%rax,8)
    incq %rax
    cmpq %rcx, %rax
    jb .Lp2_js
.Lp2_jd:
    leaq (%r15,%rcx,8), %r15     # C row += 8*nl
    incq %rbp
    cmpq %rsi, %rbp              # j < nj ?
    jb .Lp2_j
    leaq (%r13,%rsi,8), %r13     # tmp row += 8*nj
    leaq (%r14,%rcx,8), %r14     # D row += 8*nl
    decq %rbx
    jne .Lp2_row

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    vzeroupper
    ret
