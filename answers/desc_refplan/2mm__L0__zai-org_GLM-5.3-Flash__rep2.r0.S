# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)

    .text
    .globl mm2
    .type  mm2, @function

mm2:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Stack args: B at 56(%rsp), C at 64(%rsp), D at 72(%rsp)
    movq 56(%rsp), %r10        # B
    movq 64(%rsp), %r11        # C
    movq 72(%rsp), %r12        # D

    vbroadcastsd %xmm1, %ymm3  # beta broadcast (persists through both phases)

# ------------------------------------------------------------------
# Phase 1: tmp[i][j] = sum_k alpha * A[i][k] * B[k][j]
# ------------------------------------------------------------------
    movq %r8,  %r14            # A base
    movq %rsi, %r9
    andq $-4,  %r9             # r9 = nj & -4
    xorq %rbx, %rbx            # i = 0
    movq %r8,  %r13            # tmp row pointer

.p1_row:
    # zero the tmp row (vector part)
    vxorpd %ymm4, %ymm4, %ymm4
    xorq %rax, %rax
.p1_zvec:
    cmpq %r9, %rax
    jae  .p1_zscal
    vmovupd %ymm4, (%r13,%rax,8)
    addq $4, %rax
    jmp  .p1_zvec
.p1_zscal:
    cmpq %rsi, %rax
    jae  .p1_zdone
    vmovsd %xmm4, (%r13,%rax,8)
    incq %rax
    jmp  .p1_zscal
.p1_zdone:

    xorq %rbp, %rbp            # k = 0
    movq %r10, %r15            # B row pointer
.p1_k:
    cmpq %rdx, %rbp
    jae  .p1_kdone
    vmulsd (%r14,%rbp,8), %xmm0, %xmm5   # alpha * A[i][k]
    vbroadcastsd %xmm5, %ymm2
    xorq %rax, %rax
.p1_jvec:
    cmpq %r9, %rax
    jae  .p1_jscal
    vmovupd (%r13,%rax,8), %ymm4
    vmulpd (%r15,%rax,8), %ymm2, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    addq $4, %rax
    jmp  .p1_jvec
.p1_jscal:
    cmpq %rsi, %rax
    jae  .p1_jdone
    vmovsd (%r13,%rax,8), %xmm4
    vmulsd (%r15,%rax,8), %xmm2, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rax,8)
    incq %rax
    jmp  .p1_jscal
.p1_jdone:
    leaq (%r15,%rsi,8), %r15
    incq %rbp
    jmp  .p1_k
.p1_kdone:
    leaq (%r13,%rsi,8), %r13   # next tmp row
    leaq (%r14,%rdx,8), %r14   # next A row
    incq %rbx
    cmpq %rdi, %rbx
    jb   .p1_row

# ------------------------------------------------------------------
# Phase 2: D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
# ------------------------------------------------------------------
    movq %r8,  %r13            # tmp row pointer
    movq %r12, %r14            # D row pointer
    movq %r11, %r15            # C row pointer
    movq %rcx, %r9
    andq $-4,  %r9             # r9 = nl & -4
    xorq %rbx, %rbx            # i = 0

.p2_row:
    # scale D row by beta (vector part)
    xorq %rax, %rax
.p2_svec:
    cmpq %r9, %rax
    jae  .p2_sscal
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    jmp  .p2_svec
.p2_sscal:
    cmpq %rcx, %rax
    jae  .p2_sdone
    vmovsd (%r14,%rax,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp  .p2_sscal
.p2_sdone:

    xorq %rbp, %rbp            # j = 0
    movq %r11, %r15            # C row pointer
.p2_j:
    cmpq %rsi, %rbp
    jae  .p2_jdone
    vbroadcastsd (%r13,%rbp,8), %ymm2    # tmp[i][j]
    xorq %rax, %rax
.p2_lvec:
    cmpq %r9, %rax
    jae  .p2_lscal
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd (%r15,%rax,8), %ymm2, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    jmp  .p2_lvec
.p2_lscal:
    cmpq %rcx, %rax
    jae  .p2_ldone
    vmovsd (%r14,%rax,8), %xmm4
    vmulsd (%r15,%rax,8), %xmm2, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp  .p2_lscal
.p2_ldone:
    leaq (%r15,%rcx,8), %r15
    incq %rbp
    jmp  .p2_j
.p2_jdone:
    leaq (%r13,%rsi,8), %r13   # next tmp row
    leaq (%r14,%rcx,8), %r14   # next D row
    incq %rbx
    cmpq %rdi, %rbx
    jb   .p2_row

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    vzeroupper
    ret
