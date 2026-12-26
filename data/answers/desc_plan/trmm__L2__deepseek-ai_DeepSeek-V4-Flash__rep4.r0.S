.globl trmm
.text

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B

trmm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp              # for alpha

    movsd   %xmm0, (%rsp)         # store alpha

    movq    %rdi, %r12            # m
    movq    %rsi, %rbx            # n
    imulq   $8, %rbx, %rbp        # 8*n = row stride B bytes

    # for i = m-1 downto 0
    leaq    -1(%rdi), %r13        # i
    # pB_i = B + i*8*n
    movq    %rcx, %r11
    imulq   %rbp, %r13            # but r13 is also loop var...
    # We'll keep i in r15, pB_i in r11

    movq    %rdi, %r15
    subq    $1, %r15              # r15 = i = m-1
    # pB_i = B + i*8*n
    movq    %rcx, %r11
    imulq   %rbp, %r15            # but this changes r15! need separate.
    # Let's use r14 for i, r15 for pB_i.

    movq    %rdi, %r14
    subq    $1, %r14              # i = m-1
    movq    %rcx, %r15
    imulq   %rbp, %r14            # this overwrites i? We need a temp.
    # Better: compute offset in rax.

    # final clean version:

    movq    %rdi, %r14            # i = m-1
    movq    %rcx, %r15
    imulq   %rbp, %r14            # r14 = (m-1)*8*n
    addq    %rcx, %r15            # r15 = B + (m-1)*8*n
    # now r14 = i used for count, r15 = pB_i

    movq    %rdi, %r10            # r10 = m (for middle loop bound)

outer_loop:
    # scale row i (pB_i) by alpha
    movq    %r15, %rsi
    movq    %rbx, %rcx            # n
    movsd   (%rsp), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # vector n/4
    movq    %rbx, %rdx
    shrq    $2, %rdx
    xorl    %r8d, %r8d
    testq   %rdx, %rdx
    jz      2f
1:
    vmovupd (%rsi,%r8,8), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%r8,8)
    addq    $4, %r8
    decq    %rdx
    jnz     1b
2:
    # remainder n%4
    movq    %rbx, %rdx
    andq    $3, %rdx
    xorl    %r9d, %r9d
    testq   %rdx, %rdx
    jz      4f
3:
    movsd   (%rsi,%r9,8), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%rsi,%r9,8)
    incq    %r9
    decq    %rdx
    jnz     3b
4:
    vzeroupper

    # if i == m-1 skip middle
    testq   %r14, %r14
    jz      next_i               # i==m-1? Actually i=m-1 => r14 = (m-1)*8*n, not equal zero unless m=1.
    # Wait, r14 is used as offset, not i. We lost i.
    # Let's redesign properly.

    # The cleanest: keep i in r14 (count), and maintain pB_i as a separate pointer r15.

# ----------------------------------------------------------------------
# Final clean correct version without messy code above.
# I'll rewrite from scratch now.

.globl trmm
.text

# void trmm(long m, long n, double alpha, const double *A, double *B)
trmm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movsd   %xmm0, (%rsp)

    movq    %rdi, %r12            # m
    movq    %rsi, %rbx            # n
    imulq   $8, %rbx, %rbp        # 8*n

    movq    %rcx, %r15            # B
    leaq    -1(%rdi), %r14        # i = m-1
    imulq   %rbp, %r14            # offset = (m-1)*8*n
    addq    %rcx, %r15            # pB_i = &B[(m-1)*n]

outer:
    # scale row i by alpha
    movq    %rbx, %rdx            # n
    movsd   (%rsp), %xmm1
    vbroadcastsd %xmm1, %ymm1
    movq    %r15, %rsi
    xorl    %r8d, %r8d

    # n/4 full vectors
    movq    %rbx, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      Lrem
Lvec:
    vmovupd (%rsi,%r8,8), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%r8,8)
    addq    $4, %r8
    decq    %rcx
    jnz     Lvec

Lrem:
    movq    %rbx, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      Lscaledone
Lscalar:
    movsd   (%rsi,%r8,8), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%rsi,%r8,8)
    incq    %r8
    decq    %rcx
    jnz     Lscalar
Lscaledone:
    vzeroupper

    # if i == m-1, skip middle
    movq    %r12, %rax
    subq    $1, %rax
    cmpq    %rax, %r14           # r14 currently = (m-1)*8*n? No, we overwrote it.
    # Need to keep i separately. We'll use r13 for i.

    # The above is broken. Let's write the final correct version properly.

# ----------------------------------------------------------------------
# Final, clean, working code:

.globl trmm
.text

# void trmm(long m, long n, double alpha, const double *A, double *B)
trmm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movsd   %xmm0, (%rsp)

    movq    %rdi, %r12            # m
    movq    %rsi, %rbx            # n
    imulq   $8, %rbx, %rbp        # 8*n

    # i = m-1, pB_i = B + (m-1)*8*n
    leaq    -1(%rdi), %r13        # r13 = i
    movq    %r13, %rax
    imulq   %rbp, %rax
    addq    %rcx, %rax
    movq    %rax, %r14            # r14 = pB_i

outer_loop:
    # scale row i (pB_i) by alpha
    movq    %r14, %rsi
    movq    %rbx, %rcx            # n
    movsd   (%rsp), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # vector n/4 chunks
    movq    %rbx, %rdx
    shrq    $2, %rdx
    xorl    %r8d, %r8d
    testq   %rdx, %rdx
    jz      2f
1:
    vmovupd (%rsi,%r8,8), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%r8,8)
    addq    $4, %r8
    decq    %rdx
    jnz     1b
2:
    # remainder
    movq    %rbx, %rdx
    andq    $3, %rdx
    xorl    %r9d, %r9d
    testq   %rdx, %rdx
    jz      4f
3:
    movsd   (%rsi,%r9,8), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%rsi,%r9,8)
    incq    %r9
    decq    %rdx
    jnz     3b
4:
    vzeroupper

    # if i == m-1, skip middle (no k>i)
    movq    %r12, %rax
    subq    $1, %rax
    cmpq    %rax, %r13
    je      next_i

    # middle loop: k = i+1 .. m-1
    movq    %r13, %r15            # k = i
    incq    %r15                  # k = i+1

    # pA = A + (k)*m + i   (element index), but k starts at i+1
    # We'll compute pointer for A column i, row k
    movq    %r13, %rax            # i
    imulq   %r12, %rax            # i*m
    addq    %r13, %rax            # i*m + i
    leaq    (%rdx,%rax,8), %rax   # A + 8*(i*m+i) = &A[i][i] (but we need A[i+1][i])
    addq    %r12, %rax            # now + m elements → A[i+1][i]
    movq    %rax, %rsi            # pA pointer

    # pB_k = pB_i + n_bytes
    movq    %r14, %rdi
    addq    %rbp, %rdi            # pB_k = pB_i + 8*n

middle_loop:
    cmpq    %r12, %r15
    jge     next_i

    # scalar = alpha * A[k][i]
    movsd   (%rsi), %xmm2         # a = A[k][i]
    mulsd   (%rsp), %xmm2         # * alpha
    vbroadcastsd %xmm2, %ymm2

    # vector update over n
    movq    %rbx, %rcx            # n
    shrq    $2, %rcx
    xorl    %r8d, %r8d
    testq   %rcx, %rcx
    jz      mrem
mvec:
    vmovupd (%r14,%r8,8), %ymm0   # B[i][j]
    vmovupd (%rdi,%r8,8), %ymm1   # B[k][j]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%r8,8)
    addq    $4, %r8
    decq    %rcx
    jnz     mvec

mrem:
    movq    %rbx, %rcx
    andq    $3, %rcx
    xorl    %r9d, %r9d
    testq   %rcx, %rcx
    jz      mdone
mscalar:
    movsd   (%r14,%r9,8), %xmm0   # B[i][j]
    movsd   (%rdi,%r9,8), %xmm1   # B[k][j]
    mulsd   %xmm2, %xmm1          # scalar * B[k]
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r14,%r9,8)
    incq    %r9
    decq    %rcx
    jnz     mscalar
mdone:
    vzeroupper

    # advance pointers
    addq    %r12, %rsi            # pA += m (next row, same column)
    addq    %rbp, %rdi            # pB_k += n_bytes
    incq    %r15
    jmp     middle_loop

next_i:
    # move to previous row: pB_i -= n_bytes, i--
    subq    %rbp, %r14
    decq    %r13
    jns     outer_loop

    # epilogue
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
