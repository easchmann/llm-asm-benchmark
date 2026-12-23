# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
# tmp = alpha * A * B ; D = beta * D + tmp * C
# GNU assembler, AT&T syntax, x86-64 System V, AVX/AVX2 only, no calls.

    .text
    .globl mm2
    .p2align 4
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Integer args: ni=rdi nj=rsi nk=rdx nl=rcx tmp=r8 A=r9
    # Stack args after return address + 6 pushes:
    #   B at 56(%rsp), C at 64(%rsp), D at 72(%rsp)
    movq %r9, %r10                  # B base (used throughout phase 1)
    movq %r8, %r13                  # tmp row pointer (advances 8*nj)
    movq %r9, %r14                  # A row pointer (advances 8*nk)
    vbroadcastsd %xmm1, %ymm3       # beta broadcast (xmm1/ymm1 clobbered later)
    movq %rsi, %r9
    andq $-4, %r9                   # r9 = nj & -4 : vector limit for j loops
    movq %rdi, %rbx                 # i counter (phase 1)

# ---------------- Phase 1: tmp = alpha * A * B ----------------
.Lrow1:
    # zero the tmp row (its contents are undefined)
    vpxor %ymm5, %ymm5, %ymm5
    xorl %eax, %eax
.Lzvec:
    cmpq %r9, %rax
    jae .Lztail
    vmovupd %ymm5, (%r13,%rax,8)
    addq $4, %rax
    jmp .Lzvec
.Lztail:
    movq %rsi, %r12
    subq %r9, %r12                  # scalar remainder count (recomputed each row)
    testq %r12, %r12
    jz .Lzdone
.Lzscal:
    vmovsd %xmm5, (%r13,%rax,8)     # store zero
    incq %rax
    decq %r12
    jnz .Lzscal
.Lzdone:
    xorl %ebp, %ebp                 # k = 0
    movq %r10, %r15                 # B row pointer (row k)
.Lkloop:
    cmpq %rdx, %rbp
    jae .Lkdone
    vmovsd (%r14,%rbp,8), %xmm5     # A[i][k]
    vmulsd %xmm0, %xmm5, %xmm5      # s = alpha * A[i][k]
    vbroadcastsd %xmm5, %ymm2       # broadcast s (low lane %xmm2 = s)
    xorl %eax, %eax                 # j = 0
.Ljvec:
    cmpq %r9, %rax
    jae .Ljtail
    vmovupd (%r15,%rax,8), %ymm1    # B[k][j..j+3]
    vmulpd %ymm2, %ymm1, %ymm4      # s * B[k][j..j+3]
    vmovupd (%r13,%rax,8), %ymm5    # tmp[i][j..j+3]
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    addq $4, %rax
    jmp .Ljvec
.Ljtail:
    movq %rsi, %r12
    subq %r9, %r12                  # scalar remainder count (recomputed each k)
    testq %r12, %r12
    jz .Ljdone
.Ljscal:
    vmovsd (%r15,%rax,8), %xmm4     # B[k][j]
    vmulsd %xmm2, %xmm4, %xmm4      # s * B[k][j]
    vmovsd (%r13,%rax,8), %xmm5     # tmp[i][j]
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r13,%rax,8)
    incq %rax
    decq %r12
    jnz .Ljscal
.Ljdone:
    leaq (%r15,%rsi,8), %r15        # next B row
    incq %rbp
    jmp .Lkloop
.Lkdone:
    leaq (%r14,%rdx,8), %r14        # next A row
    leaq (%r13,%rsi,8), %r13        # next tmp row
    decq %rbx
    jnz .Lrow1

# ---------------- Phase 2: D = beta * D + tmp * C ----------------
    movq 64(%rsp), %r10             # C base
    movq 72(%rsp), %r14             # D row pointer (starts at D base)
    movq %rcx, %r9
    andq $-4, %r9                   # r9 = nl & -4 : vector limit for l loops
    movq %r8, %r13                  # tmp row pointer (reset to base)
    movq %rdi, %rbx                 # i counter (phase 2)
.Lrow2:
    # scale the D row by beta (low lane of %ymm3/%xmm3 holds beta)
    xorl %eax, %eax
.Lsvec:
    cmpq %r9, %rax
    jae .Lstail
    vmovupd (%r14,%rax,8), %ymm5
    vmulpd %ymm3, %ymm5, %ymm5      # beta * D[i][l..l+3]
    vmovupd %ymm5, (%r14,%rax,8)
    addq $4, %rax
    jmp .Lsvec
.Lstail:
    movq %rcx, %r12
    subq %r9, %r12                  # scalar remainder count (recomputed each row)
    testq %r12, %r12
    jz .Lsdone
.Lsscal:
    vmovsd (%r14,%rax,8), %xmm5     # D[i][l]
    vmulsd %xmm3, %xmm5, %xmm5      # beta * D[i][l]
    vmovsd %xmm5, (%r14,%rax,8)
    incq %rax
    decq %r12
    jnz .Lsscal
.Lsdone:
    xorl %ebp, %ebp                 # j = 0
    movq %r10, %r15                 # C row pointer (row j)
.Lj2loop:
    cmpq %rsi, %rbp
    jae .Lj2done
    vbroadcastsd (%r13,%rbp,8), %ymm2   # broadcast tmp[i][j] (low lane %xmm2)
    xorl %eax, %eax                 # l = 0
.Llvec:
    cmpq %r9, %rax
    jae .Lltail
    vmovupd (%r15,%rax,8), %ymm1    # C[j][l..l+3]
    vmulpd %ymm2, %ymm1, %ymm4      # tmp[i][j] * C[j][l..l+3]
    vmovupd (%r14,%rax,8), %ymm5    # D[i][l..l+3]
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    addq $4, %rax
    jmp .Llvec
.Lltail:
    movq %rcx, %r12
    subq %r9, %r12                  # scalar remainder count (recomputed each j)
    testq %r12, %r12
    jz .Lldone
.Llscal:
    vmovsd (%r15,%rax,8), %xmm4     # C[j][l]
    vmulsd %xmm2, %xmm4, %xmm4      # tmp[i][j] * C[j][l]
    vmovsd (%r14,%rax,8), %xmm5     # D[i][l]
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r14,%rax,8)
    incq %rax
    decq %r12
    jnz .Llscal
.Lldone:
    leaq (%r15,%rcx,8), %r15        # next C row
    incq %rbp
    jmp .Lj2loop
.Lj2done:
    leaq (%r13,%rsi,8), %r13        # next tmp row
    leaq (%r14,%rcx,8), %r14        # next D row
    decq %rbx
    jnz .Lrow2

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
