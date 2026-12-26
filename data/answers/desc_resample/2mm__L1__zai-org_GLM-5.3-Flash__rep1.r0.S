# mm2.S — two-matrix-multiply kernel (tmp = alpha*A*B ; D = beta*D + tmp*C)
# GNU assembler, AT&T syntax, x86-64 System V, AVX (no AVX-512).
# tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
# D[i][j]   = beta * D[i][j] + sum_k tmp[i][k]*C[k][j]

    .text
    .globl mm2
    .type  mm2, @function
    .p2align 4
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $16, %rsp

    # Integer args: rdi=ni rsi=nj rdx=nk rcx=nl r8=tmp r9=A
    # SSE args:     xmm0=alpha xmm1=beta
    # Stack args:   B at 72(%rsp), C at 80(%rsp), D at 88(%rsp)
    movq  %r8,  %r11              # r11 = tmp base
    movq  %r9,  %r12              # r12 = A base / running A-pointer
    movq  72(%rsp), %r13          # r13 = B base
    movq  80(%rsp), %r14          # r14 = C base
    movq  88(%rsp), %r15          # r15 = D base
    movq  %rdi, (%rsp)            # save ni
    vmovsd %xmm0, 8(%rsp)
    vbroadcastsd 8(%rsp), %ymm5   # ymm5 = alpha  (constant)
    vmovsd %xmm1, 8(%rsp)
    vbroadcastsd 8(%rsp), %ymm4   # ymm4 = beta   (constant)

    movq  %rdi, %r10              # r10 = i = ni
    movq  %r11, %rbx              # rbx = current tmp row base
    testq %r10, %r10
    jz    .Lphase2

# ---------------- Phase 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j] ----------
# rsi=nj, rdx=nk, r10=row counter, r11=tmp base, r12=A running ptr,
# r13=B base, rbx=tmp running row base.
.L1row:
    # first term: row = alpha * A[i][0]
    vbroadcastsd (%r12), %ymm1    # broadcast A[i][0]
    addq  $8, %r12
    vmulpd %ymm5, %ymm1, %ymm1    # * alpha
    # initialize tmp row with this value
    movq  %rbx, %rbp
    movq  %rsi, %rdi
.L1iv:
    cmpq  $4, %rdi
    jb    .L1it
    vmovupd %ymm1, (%rbp)
    addq  $32, %rbp
    subq  $4, %rdi
    ja    .L1iv
.L1it:
    testq %rdi, %rdi
    jz    .L1id
    vmovsd %xmm1, (%rbp)
    addq  $8, %rbp
    decq  %rdi
    jnz   .L1it
.L1id:
    # accumulate remaining k = 1 .. nk-1
    movq  %r13, %rax              # B row for k=0
    movq  %rsi, %rdi
    shlq  $3, %rdi                # rdi = nj*8
    addq  %rdi, %rax              # rax = B + row(1)
    decq  %rdx                    # rdx = nk - 1
    jz    .L1kd
.L1k:
    vbroadcastsd (%r12), %ymm2    # broadcast A[i][k]
    addq  $8, %r12
    vmulpd %ymm5, %ymm2, %ymm2    # alpha * A[i][k]
    movq  %rbx, %rbp              # tmp row start
    movq  %rsi, %rdi
.L1j:
    cmpq  $4, %rdi
    jb    .L1jt
    vmulpd (%rax), %ymm2, %ymm0
    vaddpd (%rbp), %ymm0, %ymm0
    vmovupd %ymm0, (%rbp)
    addq  $32, %rax
    addq  $32, %rbp
    subq  $4, %rdi
    ja    .L1j
.L1jt:
    testq %rdi, %rdi
    jz    .L1jd
    vmulsd (%rax), %xmm2, %xmm0
    vaddsd (%rbp), %xmm0, %xmm0
    vmovsd %xmm0, (%rbp)
    addq  $8, %rax
    addq  $8, %rbp
    decq  %rdi
    jnz   .L1jt
.L1jd:
    decq  %rdx
    jnz   .L1k
.L1kd:
    movq  %rsi, %rdi
    shlq  $3, %rdi
    addq  %rdi, %rbx              # advance to next tmp row
    decq  %r10
    jnz   .L1row

# ---------------- Phase 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]----
# rsi=nj, rcx=nl, r10=row counter, r11=tmp base, rbx=tmp running row base,
# r14=C base, r13=D running row base, ymm4=beta.
.Lphase2:
    movq  (%rsp), %r10            # restore ni
    movq  %r11, %rbx              # rbx = tmp row base (row 0)
    movq  %r15, %r13              # r13 = D row base (row 0)
    testq %r10, %r10
    jz    .Ldone
.L2row:
    # scale D row by beta
    movq  %r13, %rbp
    movq  %rcx, %rax
.L2sv:
    cmpq  $4, %rax
    jb    .L2st
    vmulpd (%rbp), %ymm4, %ymm0
    vmovupd %ymm0, (%rbp)
    addq  $32, %rbp
    subq  $4, %rax
    ja    .L2sv
.L2st:
    testq %rax, %rax
    jz    .L2sd
    vmulsd (%rbp), %xmm4, %xmm0
    vmovsd %xmm0, (%rbp)
    addq  $8, %rbp
    decq  %rax
    jnz   .L2st
.L2sd:
    # rank-1 accumulation: D row += tmp[i][k] * C row, k = 0 .. nj-1
    movq  %rbx, %rdx              # rdx = &tmp[i][0]
    movq  %r14, %rax              # rax = C row 0
    movq  %rsi, %r8               # r8 = k = nj
    testq %r8, %r8
    jz    .L2rdone
.L2k:
    vbroadcastsd (%rdx), %ymm2    # broadcast tmp[i][k]
    addq  $8, %rdx
    movq  %r13, %rbp              # D row start
    movq  %rcx, %rdi
.L2j:
    cmpq  $4, %rdi
    jb    .L2jt
    vmulpd (%rax), %ymm2, %ymm0
    vaddpd (%rbp), %ymm0, %ymm0
    vmovupd %ymm0, (%rbp)
    addq  $32, %rax
    addq  $32, %rbp
    subq  $4, %rdi
    ja    .L2j
.L2jt:
    testq %rdi, %rdi
    jz    .L2jd
    vmulsd (%rax), %xmm2, %xmm0
    vaddsd (%rbp), %xmm0, %xmm0
    vmovsd %xmm0, (%rbp)
    addq  $8, %rax
    addq  $8, %rbp
    decq  %rdi
    jnz   .L2jt
.L2jd:
    decq  %r8
    jnz   .L2k
.L2rdone:
    movq  %rsi, %rdi
    shlq  $3, %rdi
    addq  %rdi, %rbx              # next tmp row
    movq  %rcx, %rdi
    shlq  $3, %rdi
    addq  %rdi, %r13              # next D row
    decq  %r10
    jnz   .L2row

.Ldone:
    vzeroupper
    addq  $16, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

    .size mm2, .-mm2
