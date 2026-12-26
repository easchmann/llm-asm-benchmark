# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r

    .text
    .globl bicg
    .p2align 4
bicg:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx          # rbx = m  (do this first, rdi needed below)
    movq %rsi, %r15          # r15 = n  (row loop counter)
    movq %rdx, %rbp          # rbp = A  (current row base pointer)
    movq %rcx, %r12          # r12 = s
    movq %r8,  %r13          # r13 = q
    movq %r9,  %r14          # r14 = p
    movq 56(%rsp), %rdi      # rdi = r  (ret addr at [rsp+48] after 6 pushes)

    vpxor  %xmm0, %xmm0, %xmm0   # zero (full ymm0 = 0)

    # ---------------- zero s[j], j = 0..m-1 ----------------
    xorl %esi, %esi
    movq %rbx, %rcx
.Lzero_vec:
    cmpq $4, %rcx
    jb  .Lzero_scalar
    vmovupd %ymm0, (%r12,%rsi,8)
    addq $4, %rsi
    subq $4, %rcx
    jmp .Lzero_vec
.Lzero_scalar:
    testq %rcx, %rcx
    jz  .Lzero_done
    vmovsd %xmm0, (%r12,%rsi,8)
    incq %rsi
    decq %rcx
    jmp .Lzero_scalar
.Lzero_done:

    # ---------------- main loop over rows i ----------------
.p2align 4
.Lrow:
    # q[i] = sum_j A[i][j] * p[j]   (dot product of row with p)
    vpxor  %ymm1, %ymm1, %ymm1
    xorl %esi, %esi
    movq %rbx, %rcx              # j counter = m
.Ldot_vec:
    cmpq $4, %rcx
    jb  .Ldot_scalar
    vmovupd (%rbp,%rsi,8), %ymm2
    vmulpd  (%r14,%rsi,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq $4, %rsi
    subq $4, %rcx
    jmp .Ldot_vec
.Ldot_scalar:
    testq %rcx, %rcx
    jz  .Ldot_hadd
    vmovsd (%rbp,%rsi,8), %xmm2
    vmulsd (%r14,%rsi,8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %rsi
    decq %rcx
    jmp .Ldot_scalar
.Ldot_hadd:
    vextractf128 $1, %ymm1, %xmm2   # xmm2 = [d2, d3]
    vaddpd  %xmm2, %xmm1, %xmm1     # xmm1 = [d0+d2, d1+d3]
    vhaddpd %xmm1, %xmm1, %xmm1     # both lanes = total sum
    vmovsd  %xmm1, (%r13)
    addq $8, %r13

    # s[j] += r[i] * A[i][j]  for all j
    vbroadcastsd (%rdi), %ymm3      # ymm3 = r[i] in all lanes
    xorl %esi, %esi
    movq %rbx, %rcx
.Ls_vec:
    cmpq $4, %rcx
    jb  .Ls_scalar
    vmovupd (%r12,%rsi,8), %ymm2
    vmulpd  (%rbp,%rsi,8), %ymm2, %ymm2   # A * r[i]
    vaddpd  %ymm3, %ymm2, %ymm2           # + s[j]
    vmovupd %ymm2, (%r12,%rsi,8)
    addq $4, %rsi
    subq $4, %rcx
    jmp .Ls_vec
.Ls_scalar:
    testq %rcx, %rcx
    jz  .Ls_done
    vmovsd (%r12,%rsi,8), %xmm2
    vmulsd (%rbp,%rsi,8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm3, %xmm2            # low lane of ymm3 holds r[i]
    vmovsd %xmm2, (%r12,%rsi,8)
    incq %rsi
    decq %rcx
    jmp .Ls_scalar
.Ls_done:
    # advance to next row / next q / next r
    leaq (%rbp,%rbx,8), %rbp       # A row += m doubles
    addq $8, %rdi                  # r++
    decq %r15
    jnz .Lrow

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
