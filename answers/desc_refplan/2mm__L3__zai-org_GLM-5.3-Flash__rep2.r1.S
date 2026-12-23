# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
# tmp = alpha * A * B ; D = beta * D + tmp * C
# GNU assembler, AT&T syntax, AVX (256-bit), no AVX-512, no calls.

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

    # Stack args after return address and 6 pushes:
    #   B at 56(%rsp), C at 64(%rsp), D at 72(%rsp)
    movq %r9, %r10                  # B  (still needed in phase 1)
    movq %r9, %r14                  # A row pointer (advances by 8*nk)
    movq %r8, %r13                  # tmp row pointer (advances by 8*nj)
    vbroadcastsd %xmm1, %ymm3       # beta broadcast (xmm1/ymm1 get clobbered later)
    movq %rsi, %r9
    andq $-4, %r9                   # nj & -4 (vector limit)
    movq %rdi, %rbx                 # i counter

/* ---------------- Phase 1: tmp = alpha * A * B ---------------- */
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
    movq %rsi, %r11
    subq %r9, %r11                  # remaining scalar elements
.Lzscal:
    testq %r11, %r11
    jz .Lzdone
    vmovsd %xmm5, (%r13,%rax,8)
    incq %rax
    decq %r11
    jmp .Lzscal
.Lzdone:
    # k loop over row i of A, broadcast-scaled, added into tmp row
    xorl %ebp, %ebp
    movq %r10, %r15                 # B row pointer (advances by 8*nj)
.Lkloop:
    cmpq %rdx, %rbp
    jae .Lkdone
    vmovsd (%r14,%rbp,8), %xmm5     # A[i][k]
    vmulsd %xmm0, %xmm5, %xmm5      # s = alpha * A[i][k]
    vbroadcastsd %xmm5, %ymm2
    xorl %eax, %eax
.Ljvec:
    cmpq %r9, %rax
    jae .Ljtail
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd %ymm2, %ymm1, %ymm4              # s * B[k][j..j+3]
    vmovupd (%r13,%rax,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    addq $4, %rax
    jmp .Ljvec
.Ljtail:
    movq %rsi, %r12
    subq %r9, %r12
.Ljscal:
    testq %r12, %r12
    jz .Ljdone
    vmovsd (%r15,%rax,8), %xmm5
    vmulsd %xmm5, %xmm4, %xmm4      # s * B[k][j] (_scalar)
    movq %rax, %r11
    vmovsd %xmm4, (%r13,%r11,8)
    vmulsd %xmm5, %xmm4, %xmm4      # s * B[k][j]
    vmovsd %xmm4, (%r13,%r11,8)
    vmovsd (%r13,%rax,8), %xmm6
    vaddsd %xmm5, %xmm6, %xmm6
    vmovsd %xmm6, (%r13,%rax,8)
    incq %rax
    decq %r12
    jmp .Ljscal
.Ljdone:
    leaq (%r15,%rsi,8), %r15                # next B row
    incq %rbp
    jmp .Lkloop
.Lkdone:
    leaq (%r14,%rdx,8), %r14                # next A row
    leaq (%r13,%rsi,8), %r13                # next tmp row
    decq %rbx
    jnz .Lrow1

/* ---------------- Phase 2: D = beta * D + tmp * C ---------------- */
    movq 64(%rsp), %r11                     # C
    movq 72(%rsp), %r12                     # D
    movq %rcx, %r9
    andq $-4, %r9                           # nl & -4 (vector limit)
    movq %r12, %r14                         # D row pointer (advances by 8*nl)
    movq %r8, %r13                          # tmp row pointer (advances by 8*nj)
    movq %rdi, %rbx                         # i counter
.Lrow2:
    # scale the D row by beta (ymm3 low lane also holds beta for scalars)
    xorl %eax, %eax
.Lsvec:
    cmpq %r9, %rax
    jae .Lstail
    vmovupd (%r14,%rax,8), %ymm5
    vmulpd %ymm3, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    addq $4, %rax
    jmp .Lsvec
.Lstail:
    movq %rcx, %r12
    subq %r9, %r12
.Lsscal:
    testq %r12, %r12
    jz .Lsdone
    vmovsd (%r14,%rax,8), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4              # beta * D[i][l]
    vmovsd %xmm4, (%r14,%rax,8)
    incq %rax
    decq %r12
    jmp .Lsscal
.Lsdone:
    # j loop over tmp row: broadcast, multiply by C row, add into D row
    xorl %ebp, %ebp
    movq %r11, %r15                         # C row pointer (advances by 8*nl)
.Lj2loop:
    cmpq %rsi, %rbp
    jae .Lj2done
    vbroadcastsd (%r13,%rbp,8), %ymm2
    xorl %eax, %eax
.Llvec:
    cmpq %r9, %rax
    jae .Lltail
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd %ymm2, %ymm1, %ymm0              # tmp[i][j] * C[j][l..l+3]
    vmovupd (%r14,%rax,8), %ymm5
    vaddpd %ymm0, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    addq $4, %rax
    jmp .Llvec
.Lltail:
    movq %rcx, %r12
    subq %r9, %r12
.Llscal:
    testq %r12, %r12
    jz .Lldone
    vmovsd (%r15,%rax,8), %xmm5
    vmulsd %xmm2, %xmm5, %xmm5              # tmp[i][j] * C[j][l]
    vmovsd (%r14,%rax,8), %xmm6
    vaddsd %xmm5, %xmm6, %xmm6
    vmovsd %xmm6, (%r14,%rax,8)
    incq %rax
    decq %r12
    jmp .Llscal
.Lldone:
    leaq (%r15,%rcx,8), %r15                # next C row
    incq %rbp
    jmp .Lj2loop
.Lj2done:
    leaq (%r13,%rsi,8), %r13                # next tmp row
    leaq (%r14,%rcx,8), %r14                # next D row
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
