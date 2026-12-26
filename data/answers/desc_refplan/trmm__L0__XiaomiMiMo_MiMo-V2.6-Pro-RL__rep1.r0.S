/*
 * void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 * B(i,:) = alpha * ( B(i,:) + sum_{k=i+1..m-1} A(k,i) * B(k,:) ),  i = 0..m-1
 * A is unit lower triangular (only A(k,i) with k > i is used), A and B are
 * row-major, m and n are runtime values, both >= 1.
 *
 * Registers (System V):
 *   rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha
 *   r9  = i, r8  = &B[i]
 *   r11 = k, r10 = &B[k], rax = &A[k][i]
 *   rbx = j (callee-saved), r12 = n & ~3 (callee-saved)
 *
 * Rows i are processed from top to bottom: at the moment row i is updated,
 * every row k > i still holds its original input, so the update is in place.
 * The accumulation order per element (increasing k, then multiply by alpha)
 * is exactly the order of the C reference code.
 */

        .file   "trmm.S"
        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %r12

        # alpha in all four 64-bit lanes (xmm0[0] keeps alpha as well)
        vbroadcastsd    %xmm0, %ymm0

        movq    %rsi, %r12
        andq    $-4, %r12              # r12 = n & ~3 : number of columns covered by vectors

        xorq    %r9, %r9               # i = 0
        movq    %rcx, %r8              # r8 = &B[i] = B + 8*n*i

.Lnext_i:
        cmpq    %rdi, %r9
        jge     .Ldone

        leaq    1(%r9), %r11           # k = i + 1
        cmpq    %rdi, %r11
        jge     .Lscale                # last row: nothing below the diagonal

        # rax = &A[k][i] = A + 8*(k*m + i),  with k = i+1
        movq    %r11, %rax
        imulq   %rdi, %rax
        addq    %r9, %rax
        leaq    (%rdx,%rax,8), %rax

        # r10 = &B[k] = &B[i] + 8*n,  with k = i+1
        leaq    (%r8,%rsi,8), %r10

.Lk:
        cmpq    %rdi, %r11
        jge     .Lscale

        vbroadcastsd    (%rax), %ymm2          # a = A[k][i] in every lane

        xorq    %rbx, %rbx                     # j = 0
.Lvec:
        cmpq    %r12, %rbx
        jge     .Lscal

        vmovupd (%r8,%rbx,8), %ymm3            # B[i][j..j+3]
        vmovupd (%r10,%rbx,8), %ymm4           # B[k][j..j+3]
        vmulpd  %ymm2, %ymm4, %ymm4            # a * B[k][j..j+3]
        vaddpd  %ymm3, %ymm4, %ymm3
        vmovupd %ymm3, (%r8,%rbx,8)
        addq    $4, %rbx
        jmp     .Lvec

.Lscal:
        cmpq    %rsi, %rbx
        jge     .Lnext_k

        vmovsd  (%r8,%rbx,8), %xmm3
        vmovsd  (%r10,%rbx,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4            # low lane of ymm2 is A[k][i]
        vaddsd  %xmm3, %xmm4, %xmm3
        vmovsd  %xmm3, (%r8,%rbx,8)
        incq    %rbx
        jmp     .Lscal

.Lnext_k:
        incq    %r11                           # k++
        leaq    (%rax,%rdi,8), %rax            # &A[k][i] += 8*m
        leaq    (%r10,%rsi,8), %r10            # &B[k]    += 8*n
        jmp     .Lk

.Lscale:
        xorq    %rbx, %rbx                     # j = 0
.Lscale_vec:
        cmpq    %r12, %rbx
        jge     .Lscale_scal

        vmovupd (%r8,%rbx,8), %ymm3
        vmulpd  %ymm0, %ymm3, %ymm3
        vmovupd %ymm3, (%r8,%rbx,8)
        addq    $4, %rbx
        jmp     .Lscale_vec

.Lscale_scal:
        cmpq    %rsi, %rbx
        jge     .Lnext_row

        vmovsd  (%r8,%rbx,8), %xmm3
        vmulsd  %xmm0, %xmm3, %xmm3            # low lane of ymm0 holds alpha
        vmovsd  %xmm3, (%r8,%rbx,8)
        incq    %rbx
        jmp     .Lscale_scal

.Lnext_row:
        leaq    (%r8,%rsi,8), %r8              # &B[i] += 8*n
        incq    %r9                            # i++
        jmp     .Lnext_i

.Ldone:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret

        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
