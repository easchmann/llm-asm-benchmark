# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C = alpha*A*B + beta*C   (row-major, no aliasing, all dims >= 1)
#
# System V args: ni=rdi, nj=rsi, nk=rdx, C=rcx, A=r8, B=r9,
#                alpha=xmm0, beta=xmm1

    .text
    .globl gemm
gemm:
    push rbx

    # rbx = nj & -4 : end of the vector (4-wide) part over columns
    mov   rbx, rsi
    and   rbx, -4

    # ymm5 = beta broadcast to 4 lanes (kept across all loops)
    vbroadcastsd ymm5, xmm1

    # r10 will walk rows of B, r11 is k, rax is the column index j
    # rdi counts remaining rows, rcx = current row of C, r8 = current row of A
    # rdx (nk) and rsi (nj) stay untouched as bounds/strides

.row_loop:
    # ---- C row *= beta : vector part ----
    xor   eax, eax
    test  rbx, rbx
    jz    .beta_scalar
.beta_vec:
    vmovupd ymm3, [rcx + rax*8]
    vmulpd  ymm3, ymm3, ymm5
    vmovupd [rcx + rax*8], ymm3
    add   rax, 4
    cmp   rax, rbx
    jb    .beta_vec
.beta_scalar:
    # ---- C row *= beta : scalar tail (columns rbx .. nj-1) ----
    mov   rax, rbx
    cmp   rax, rsi
    jae   .k_init
.beta_scal:
    vmovsd  xmm3, [rcx + rax*8]
    vmulsd  xmm3, xmm3, xmm1
    vmovsd  [rcx + rax*8], xmm3
    inc   rax
    cmp   rax, rsi
    jb    .beta_scal

.k_init:
    mov   r10, r9              # row k of B starts at B
    xor   r11d, r11d           # k = 0
    test  rdx, rdx
    jz    .next_row

.k_loop:
    # s = alpha * A[i][k]; broadcast to ymm2
    vmulsd  xmm2, xmm0, [r8 + r11*8]
    vbroadcastsd ymm2, xmm2

    # ---- C[i][j..j+3] += s * B[k][j..j+3] : vector part ----
    xor   eax, eax
    test  rbx, rbx
    jz    .k_scalar
.k_vec:
    vmovupd ymm3, [r10 + rax*8]
    vmulpd  ymm3, ymm3, ymm2
    vmovupd ymm4, [rcx + rax*8]
    vaddpd  ymm4, ymm4, ymm3
    vmovupd [rcx + rax*8], ymm4
    add   rax, 4
    cmp   rax, rbx
    jb    .k_vec

.k_scalar:
    # ---- scalar tail: C[i][j] += s * B[k][j] ----
    mov   rax, rbx
    cmp   rax, rsi
    jae   .k_next
.k_scal:
    vmovsd  xmm3, [r10 + rax*8]
    vmulsd  xmm3, xmm3, xmm2
    vaddsd  xmm3, xmm3, [rcx + rax*8]
    vmovsd  [rcx + rax*8], xmm3
    inc   rax
    cmp   rax, rsi
    jb    .k_scal

.k_next:
    lea   r10, [r10 + rsi*8]       # advance to row k+1 of B
    inc   r11
    cmp   r11, rdx
    jb    .k_loop

.next_row:
    lea   rcx, [rcx + rsi*8]       # advance to next row of C
    lea   r8,  [r8 + rdx*8]        # advance to next row of A
    dec   rdi
    jnz   .row_loop

    pop   rbx
    vzeroupper
    ret
