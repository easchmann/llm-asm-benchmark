/* gemm: C = alpha * A * B + beta * C (row-major, double precision)
 *
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * Arguments (System V): rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta,
 *                       rcx=C, r8=A, r9=B
 *
 * Phase 1 scales C by beta. Phase 2 accumulates, for each (i,k),
 * C[i][:] += (alpha*A[i][k]) * B[k][:], using SSE2 packed operations
 * with a scalar tail for odd nj.
 */

    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    movq %rdi, %r14            # r14 = ni
    movq %rsi, %r12            # r12 = nj
    movq %rdx, %r13            # r13 = nk
    movq %rcx, %r15            # r15 = C base
    movq %r8,  %rbp            # rbp = A base
    # r9 = B base (kept unchanged)

    /* ---------- Phase 1: C *= beta ---------- */
    movq %r14, %rax
    imulq %r12, %rax           # rax = ni*nj (element count)
    movq %r15, %rdi            # rdi = running pointer into C
    movq %rax, %rcx            # rcx = remaining count
    unpcklpd %xmm1, %xmm1      # xmm1 = {beta, beta}

scale_loop2:
    cmpq $2, %rcx
    jb scale_tail
    movupd (%rdi), %xmm2
    mulpd %xmm1, %xmm2
    movupd %xmm2, (%rdi)
    addq $16, %rdi
    subq $2, %rcx
    jmp scale_loop2

scale_tail:
    testq %rcx, %rcx
    jz scale_done
    movsd (%rdi), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%rdi)

scale_done:

    /* ---------- Phase 2: C += alpha * A * B ---------- */
    xorq %rbx, %rbx            # rbx = i

i_loop:
    cmpq %r14, %rbx
    jge all_done

    # r10 = &C[i][0] = C + i*nj*8
    movq %rbx, %rax
    imulq %r12, %rax
    leaq (%r15,%rax,8), %r10

    # r11 = &A[i][0] = A + i*nk*8
    movq %rbx, %rax
    imulq %r13, %rax
    leaq (%rbp,%rax,8), %r11

    xorq %rsi, %rsi            # rsi = k
    movq %r9, %r8              # r8 = &B[k][0], starts at B

k_loop:
    cmpq %r13, %rsi
    jge k_done

    # xmm2 = {alpha*A[i][k], alpha*A[i][k]}
    movsd (%r11,%rsi,8), %xmm2
    mulsd %xmm0, %xmm2
    unpcklpd %xmm2, %xmm2

    xorq %rdx, %rdx            # rdx = j

j_loop2:
    leaq 2(%rdx), %rax
    cmpq %r12, %rax
    ja j_tail

    movupd (%r8,%rdx,8), %xmm3     # B[k][j..j+1]
    mulpd %xmm2, %xmm3
    movupd (%r10,%rdx,8), %xmm4    # C[i][j..j+1]
    addpd %xmm3, %xmm4
    movupd %xmm4, (%r10,%rdx,8)
    addq $2, %rdx
    jmp j_loop2

j_tail:
    cmpq %r12, %rdx
    jge j_done
    movsd (%r8,%rdx,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd (%r10,%rdx,8), %xmm3
    movsd %xmm3, (%r10,%rdx,8)
    incq %rdx
    jmp j_tail

j_done:
    leaq (%r8,%r12,8), %r8     # advance to next row of B
    incq %rsi
    jmp k_loop

k_done:
    incq %rbx
    jmp i_loop

all_done:
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
