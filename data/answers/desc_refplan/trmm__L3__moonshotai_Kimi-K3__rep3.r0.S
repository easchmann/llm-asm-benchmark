# trmm: B = alpha * A^T * B
#   A is m x m unit lower triangular (row-major), only entries A[k][i] with
#   k > i are read; the diagonal is taken as 1.
#   B is m x n row-major, input and output.
#
# Result row i = alpha * (B row i + sum_{k=i+1..m-1} A[k][i] * B row k).
# Rows are processed in increasing i; row i only reads rows k > i, which have
# not been overwritten yet, so everything is done in place.
#
# System V: m=rdi, n=rsi, A=rdx, B=rcx, alpha=xmm0.
#
# Register use:
#   rbx  = column index j                 (callee-saved)
#   r12  = n & -4 (end of 4-wide vector)  (callee-saved)
#   r9   = row index i
#   r8   = &B[i][0]
#   r11  = k
#   r10  = &B[k][0], advances by 8*n per k
#   rax  = &A[k][i], advances by 8*m per k
#   ymm0 = alpha broadcast to all 4 lanes (xmm0 low lane keeps alpha)
#   ymm2 = broadcast A[k][i]
#   ymm3, ymm4 = temporaries

    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12

    movq    %rsi, %r12
    andq    $-4, %r12               # r12 = n & -4

    vunpcklpd %xmm0, %xmm0, %xmm0   # xmm0 = [alpha, alpha]
    vinsertf128 $1, %xmm0, %ymm0, %ymm0   # ymm0 = [alpha]*4

    xorq    %r9, %r9                # i = 0
    movq    %rcx, %r8               # r8 = &B[0][0]

.Lrow_loop:
    cmpq    %rdi, %r9
    jge     .Ldone

    leaq    1(%r9), %r11            # k = i + 1
    leaq    (%r8,%rsi,8), %r10      # r10 = &B[i+1][0]
    movq    %r9, %rax
    imulq   %rdi, %rax              # rax = i*m
    addq    %rdi, %rax              # rax = (i+1)*m
    addq    %r9, %rax               # rax = (i+1)*m + i
    leaq    (%rdx,%rax,8), %rax     # rax = &A[i+1][i]

.Lk_loop:
    cmpq    %rdi, %r11
    jge     .Lscale
    vbroadcastsd (%rax), %ymm2      # ymm2 = A[k][i] in all lanes

    xorq    %rbx, %rbx              # j = 0
.Lk_vec:                            # vector part: j < r12
    cmpq    %r12, %rbx
    jge     .Lk_scalar
    vmovupd (%r10,%rbx,8), %ymm3    # B[k][j..j+3]
    vmovupd (%r8,%rbx,8), %ymm4     # B[i][j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rbx,8)     # B[i][j] += A[k][i] * B[k][j]
    addq    $4, %rbx
    jmp     .Lk_vec
.Lk_scalar:                         # scalar tail: j < n
    cmpq    %rsi, %rbx
    jge     .Lk_next
    vmovsd  (%r10,%rbx,8), %xmm3
    vmovsd  (%r8,%rbx,8), %xmm4
    vmulsd  %xmm3, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%rbx,8)
    incq    %rbx
    jmp     .Lk_scalar
.Lk_next:
    incq    %r11                    # k++
    leaq    (%r10,%rsi,8), %r10     # advance to next row of B
    leaq    (%rax,%rdi,8), %rax     # advance to next row of A
    jmp     .Lk_loop

.Lscale:                            # B[i][*] *= alpha
    xorq    %rbx, %rbx
.Ls_vec:
    cmpq    %r12, %rbx
    jge     .Ls_scalar
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     .Ls_vec
.Ls_scalar:
    cmpq    %rsi, %rbx
    jge     .Lnext_row
    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    incq    %rbx
    jmp     .Ls_scalar

.Lnext_row:
    incq    %r9                     # i++
    leaq    (%r8,%rsi,8), %r8       # advance to next row of B
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size   trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
