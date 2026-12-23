# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# tmp = alpha * A * B ;  D = beta * D + tmp * C
#
# GNU assembler, AT&T syntax, x86-64 System V. Uses AVX/AVX2 (256-bit), no
# AVX-512, no function calls.
#
# Register plan (System V):
#   ni=rdi, nj=rsi, nk=rdx, nl=rcx, tmp=r8, A=r9, alpha=xmm0, beta=xmm1,
#   B/C/D on the stack.
# After pushing rbx,rbp,r12-r15 (48 bytes) the stack args sit at:
#   B = 56(%rsp), C = 64(%rsp), D = 72(%rsp)
#
# Phase 1 (tmp = alpha*A*B): rbx = i counter, r14 = row ptr A (adv 8*nk),
#   r13 = row ptr tmp (adv 8*nj), r15 = row ptr B (adv 8*nj), rbp = k,
#   rax = j, r9 = nj & -4, r10 = B base, rdi = 8*nj, r12 = ni.
# Phase 2 (D = beta*D + tmp*C): r14 = row ptr D (adv 8*nl),
#   r13 = row ptr tmp (adv 8*nj), r15 = row ptr C (adv 8*nl), rbp = j,
#   rax = l, r9 = nl & -4, r11 = C base, rdx = 8*nl, ymm3 = beta broadcast.

    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq    %rdi, %r12              # save ni
    movq    56(%rsp), %r10          # B
    movq    64(%rsp), %r11          # C

    movq    %rsi, %rdi
    shlq    $3, %rdi                # rdi = 8*nj (tmp/B row stride)
    movq    %r12, %rbx              # rbx = ni (row counter)
    movq    %r9, %r14               # r14 = A row 0
    movq    %rsi, %r9
    andq    $-4, %r9                # r9 = nj & -4 (vector limit)
    movq    %r8, %r13               # r13 = tmp row 0

# ---------------- Phase 1: tmp = alpha * A * B ----------------
.Li1:
    # Zero tmp row i (its contents are undefined)
    vpxor   %xmm4, %xmm4, %xmm4
    xorl    %eax, %eax
.Lzv:
    cmpq    %r9, %rax
    jae     .Lzt
    vmovups %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lzv
.Lzt:
    cmpq    %rsi, %rax
    jae     .Lzdone
    vmovsd  %xmm4, (%r13,%rax,8)
    incq    %rax
    jmp     .Lzt
.Lzdone:
    movq    %r10, %r15              # r15 = B row k = 0
    xorl    %ebp, %ebp              # k = 0
.Lk:
    cmpq    %rdx, %rbp              # k < nk ?
    jae     .Lkdone
    # s = alpha * A[i][k], broadcast
    vmovsd  (%r14,%rbp,8), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vbroadcastsd %xmm5, %ymm2
    xorl    %eax, %eax              # j = 0
.Lkv:
    cmpq    %r9, %rax               # vector part: j < nj & -4
    jae     .Lks
    vmovups (%r15,%rax,8), %ymm5    # B[k][j..j+3]
    vmulpd  %ymm2, %ymm5, %ymm5     # s * B[k][j..] = alpha*A[i][k]*B[k][j..]
    vaddpd  (%r13,%rax,8), %ymm5, %ymm5
    vmovups %ymm5, (%r13,%rax,8)    # tmp[i][j..] += ...
    addq    $4, %rax
    jmp     .Lkv
.Lks:
    cmpq    %rsi, %rax              # scalar tail: j < nj
    jae     .Lknext
    vmovsd  (%r15,%rax,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vaddsd  (%r13,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r13,%rax,8)
    incq    %rax
    jmp     .Lks
.Lknext:
    addq    %rdi, %r15              # next row of B
    incq    %rbp
    jmp     .Lk
.Lkdone:
    leaq    (%r14,%rdx,8), %r14     # A row += 8*nk
    addq    %rdi, %r13              # tmp row += 8*nj
    decq    %rbx
    jnz     .Li1

# ---------------- Phase 2: D = beta*D + tmp*C ----------------
    movq    %r12, %rbx              # rbx = ni
    movq    72(%rsp), %r14          # r14 = D row 0
    movq    %rcx, %r9
    andq    $-4, %r9                # r9 = nl & -4
    movq    %rcx, %rdx
    shlq    $3, %rdx                # rdx = 8*nl (C/D row stride)
    vbroadcastsd %xmm1, %ymm3       # ymm3 = beta broadcast
    movq    %r8, %r13               # r13 = tmp row 0 (set ONCE, then advanced)

.Li2:
    # Scale D row i by beta
    xorl    %eax, %eax              # l = 0
.Ldv:
    cmpq    %r9, %rax               # vector part: l < nl & -4
    jae     .Ldt
    vmovups (%r14,%rax,8), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vmovups %ymm5, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Ldv
.Ldt:
    cmpq    %rcx, %rax              # scalar tail: l < nl
    jae     .Lddone
    vmovsd  (%r14,%rax,8), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  %xmm5, (%r14,%rax,8)
    incq    %rax
    jmp     .Ldt
.Lddone:
    movq    %r11, %r15              # r15 = C row j = 0
    xorl    %ebp, %ebp              # j = 0
.Lj:
    cmpq    %rsi, %rbp              # j < nj ?
    jae     .Ljdone
    vbroadcastsd (%r13,%rbp,8), %ymm2   # tmp[i][j]
    xorl    %eax, %eax              # l = 0
.Lcv:
    cmpq    %r9, %rax               # vector part: l < nl & -4
    jae     .Lcs
    vmovups (%r15,%rax,8), %ymm5    # C[j][l..l+3]
    vmulpd  %ymm2, %ymm5, %ymm5     # tmp[i][j] * C[j][l..]
    vaddpd  (%r14,%rax,8), %ymm5, %ymm5
    vmovups %ymm5, (%r14,%rax,8)    # D[i][l..] += ...
    addq    $4, %rax
    jmp     .Lcv
.Lcs:
    cmpq    %rcx, %rax              # scalar tail: l < nl
    jae     .Lcnext
    vmovsd  (%r15,%rax,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vaddsd  (%r14,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r14,%rax,8)
    incq    %rax
    jmp     .Lcs
.Lcnext:
    addq    %rdx, %r15              # next row of C
    incq    %rbp
    jmp     .Lj
.Ljdone:
    addq    %rdx, %r14              # D row += 8*nl
    addq    %rdi, %r13              # tmp row += 8*nj
    decq    %rbx
    jnz     .Li2

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   mm2, .-mm2
