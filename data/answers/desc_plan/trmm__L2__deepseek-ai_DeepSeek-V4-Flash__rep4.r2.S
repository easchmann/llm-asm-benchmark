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

    # i = m-1
    leaq    -1(%rdi), %r13        # r13 = i

    # pB_i = B + i*8*n
    movq    %r13, %rax
    imulq   %rbp, %rax
    addq    %rcx, %rax
    movq    %rax, %r14            # r14 = pB_i

outer_loop:
    # scale row i (pB_i) by alpha
    movq    %r14, %rsi            # base of row i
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

    # if i == m-1, skip middle loop
    movq    %r12, %rax
    subq    $1, %rax
    cmpq    %rax, %r13
    je      next_i

    # middle loop over k = i+1 .. m-1
    movq    %r13, %r15            # k = i
    incq    %r15                  # k = i+1

    # pA = A + (i+1)*m + i   (element index)
    movq    %r13, %rax            # i
    imulq   %r12, %rax            # i*m
    addq    %r13, %rax            # i*m + i
    leaq    (%rdx,%rax,8), %rsi   # A + 8*(i*m+i) = &A[i][i]
    addq    %r12, %rsi            # now + m elements → A[i+1][i]

    # pB_k = pB_i + n_bytes
    movq    %r14, %rdi
    addq    %rbp, %rdi            # pB_k = pB_i + 8*n

middle_loop:
    cmpq    %r12, %r15            # k >= m?
    jge     next_i

    # scalar = alpha * A[k][i]
    movsd   (%rsi), %xmm2         # a = A[k][i]
    mulsd   (%rsp), %xmm2         # * alpha
    vbroadcastsd %xmm2, %ymm2

    # vector update over n
    movq    %rbx, %rcx
    shrq    $2, %rcx
    xorl    %r8d, %r8d
    testq   %rcx, %rcx
    jz      rem_start
vec_loop:
    vmovupd (%r14,%r8,8), %ymm0   # B[i][j]
    vmovupd (%rdi,%r8,8), %ymm1   # B[k][j]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%r8,8)
    addq    $4, %r8
    decq    %rcx
    jnz     vec_loop

rem_start:
    movq    %rbx, %rcx
    andq    $3, %rcx
    xorl    %r9d, %r9d
    testq   %rcx, %rcx
    jz      done_updates
scalar_loop:
    movsd   (%r14,%r9,8), %xmm0   # B[i][j]
    movsd   (%rdi,%r9,8), %xmm1   # B[k][j]
    mulsd   %xmm2, %xmm1          # scalar * B[k]
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r14,%r9,8)
    incq    %r9
    decq    %rcx
    jnz     scalar_loop
done_updates:
    vzeroupper

    # advance pointers
    addq    %r12, %rsi            # pA += m (next row, same column)
    addq    %rbp, %rdi            # pB_k += n_bytes
    incq    %r15                  # k++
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
