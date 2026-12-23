# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# B[i][:] = alpha * ( B[i][:] + sum_{k>i} A[k][i] * B[k][:] )
#
# A is unit lower triangular (only k > i entries used), B updated in place:
# rows are processed in increasing i, and row i is only ever used as a
# source for rows processed *before* it, so overwriting row i is safe.
#
# GNU assembler, AT&T syntax, System V x86-64.

    .text
    .globl trmm
    .type  trmm, @function
trmm:
    push    %rbx
    push    %r12
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    mov     %rsi, %r12
    and     $-4, %r12               # r12 = n & ~3 : vector column bound
    vbroadcastsd %xmm0, %ymm0       # ymm0 = alpha broadcast (low xmm0 lane kept)

    xor     %r9d, %r9d              # r9 = i (row index)
    mov     %rcx, %r8               # r8 = B + 8*n*i  (row i of B)
.row_loop:
    # rax = &A[(i+1)*m + i] = A + 8*((i+1)*m + i)
    lea     1(%r9), %rax
    imul    %rdi, %rax
    add     %r9, %rax
    lea     (%rdx,%rax,8), %rax
    # r10 = B + 8*n*(i+1) (row i+1 of B)
    lea     (%r8,%rsi,8), %r10
    lea     1(%r9), %r11            # r11 = k = i+1
    jmp     .k_check
.k_loop:
    vbroadcastsd (%rax), %ymm2       # ymm2 = A[k][i]
    xor     %ebx, %ebx              # j = 0
.vec_loop:
    cmp     %r12, %rbx
    jae     .vec_done
    vmovupd (%r10,%rbx,8), %ymm3     # B[k][j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm3      # A[k][i] * B[k][j..]
    vmovupd (%r8,%rbx,8), %ymm4      # B[i][j..]
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rbx,8)
    add     $4, %rbx
    jmp     .vec_loop
.vec_done:
    mov     %r12, %rbx
.sca_loop:
    cmp     %rsi, %rbx
    jae     .sca_done
    vmovsd  (%r10,%rbx,8), %xmm3     # B[k][j]
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%r8,%rbx,8), %xmm4      # B[i][j]
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%rbx,8)
    add     $1, %rbx
    jmp     .sca_loop
.sca_done:
    lea     (%rax,%rdi,8), %rax      # advance to A[k+1][i]  (+8*m bytes)
    lea     (%r10,%rsi,8), %r10      # advance to row k+1 of B
    add     $1, %r11
.k_check:
    cmp     %rdi, %r11
    jb      .k_loop
    # scale row i by alpha
    xor     %ebx, %ebx
.vscale:
    cmp     %r12, %rbx
    jae     .vscale_done
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    add     $4, %rbx
    jmp     .vscale
.vscale_done:
    mov     %r12, %rbx
.sscale:
    cmp     %rsi, %rbx
    jae     .sscale_done
    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    add     $1, %rbx
    jmp     .sscale
.sscale_done:
    lea     (%r8,%rsi,8), %r8        # advance to row i+1 of B
    add     $1, %r9
    cmp     %rdi, %r9
    jb      .row_loop

    pop     %r12
    pop     %rbx
    vzeroupper
    ret
    .size trmm, .-trmm
