# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V: ni=rdi, nj=rsi, nk=rdx, C=rcx, A=r8, B=r9,
#           alpha=xmm0, beta=xmm1
#
# Register usage (after prologue):
#   rdi : remaining rows of C (counts down)
#   rsi : nj (unchanged)
#   rdx : nk (unchanged)
#   rcx : current row of C
#   r8  : current row of A
#   r9  : base of B
#   r10 : current row k of B
#   r11 : k
#   rax : column index j
#   rbx : nj & -4  (end of the 4-wide vector part over columns)
#   rbp : 8*nj (bytes per row of C/B)
#   xmm0: alpha (kept), xmm1: beta (kept)
#   ymm5: beta broadcast to 4 lanes
#   ymm2: broadcast of alpha * A[i][k]
#   ymm3, ymm4: temporaries

    .text
    .globl gemm
    .type  gemm, @function
gemm:
    push %rbx
    push %rbp

    mov  %rsi, %rbx
    and  $-4, %rbx            # rbx = nj & -4
    mov  %rsi, %rbp
    sal  $3, %rbp             # rbp = 8*nj

    # ymm5 = beta broadcast to 4 lanes
    vmovddup   %xmm1, %xmm5
    vinsertf128 $0, %xmm5, %ymm5, %ymm5

.Lrow:
    # ---- scale row i of C by beta ----
    xor  %eax, %eax
    cmp  %rbx, %rax
    jae  .Lbscalar
.Lbvec:
    vmovups (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovups %ymm3, (%rcx,%rax,8)
    add  $4, %rax
    cmp  %rbx, %rax
    jb   .Lbvec
.Lbscalar:
    mov  %rbx, %rax
    cmp  %rsi, %rax
    jae  .Lbscale_done
.Lbscal:
    vmovsd (%rcx,%rax,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vmovsd %xmm3, (%rcx,%rax,8)
    inc  %rax
    cmp  %rsi, %rax
    jb   .Lbscal
.Lbscale_done:

    # ---- k loop: C[i][:] += alpha * A[i][k] * B[k][:] ----
    xor  %r11d, %r11d
    mov  %r9, %r10            # r10 = row k of B
.Lk:
    cmp  %rdx, %r11
    jae  .Lkdone

    # s = alpha * A[i][k], broadcast to ymm2
    vmovsd (%r8,%r11,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # vector part over columns
    xor  %eax, %eax
    cmp  %rbx, %rax
    jae  .Lkscalar
.Lvec:
    vmovups (%rcx,%rax,8), %ymm3
    vmovups (%r10,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm4
    vmovups %ymm4, (%rcx,%rax,8)
    add  $4, %rax
    cmp  %rbx, %rax
    jb   .Lvec
.Lkscalar:
    mov  %rbx, %rax
    cmp  %rsi, %rax
    jae  .Lknext
.Lscal:
    vmovsd (%rcx,%rax,8), %xmm3
    vmovsd (%r10,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%rcx,%rax,8)
    inc  %rax
    cmp  %rsi, %rax
    jb   .Lscal
.Lknext:
    add  %rbp, %r10           # next row of B
    inc  %r11
    jmp  .Lk
.Lkdone:

    # advance to next row of C and A
    add  %rbp, %rcx
    lea  (%r8,%rdx,8), %r8    # A row advances by 8*nk

    dec  %rdi
    jnz  .Lrow

    pop  %rbp
    pop  %rbx
    vzeroupper
    ret

    .size gemm, .-gemm
