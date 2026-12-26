# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*B[k][j]
#
# System V registers on entry:
#   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta
#   rcx = C,  r8 = A,  r9 = B
#
# Register usage inside:
#   rdi : remaining rows of C
#   rcx : current row of C, advances by 8*nj per row
#   r8  : current row of A, advances by 8*nk per row
#   rbx : nj & -4 (end of the 4-wide vector part)  [callee-saved]
#   r11 : k index
#   r10 : row k of B, advances by 8*nj per k
#   rax : column index j
#   xmm0/xmm1 : alpha / beta (kept intact)
#   ymm5 : beta broadcast to 4 lanes
#   ymm2 : broadcast of alpha * A[i][k]
#   ymm3/ymm4, xmm3/xmm4 : temporaries

    .text
    .globl gemm
    .type  gemm, @function
gemm:
    push %rbx

    mov  %rsi, %rbx            # rbx = nj
    and  $-4, %rbx             # rbx = nj & -4 (vector part end)
    vbroadcastsd %xmm1, %ymm5  # ymm5 = beta in all four lanes

.row_loop:                     # loop over rows i of C
    xor  %eax, %eax            # j = 0

    # ---- scale this row of C by beta: vector part ----
.vs_scale:
    cmp  %rbx, %rax
    jae  .ss_scale
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    add  $4, %rax
    jmp  .vs_scale

    # ---- scale this row of C by beta: scalar tail ----
.ss_scale:
    cmp  %rsi, %rax
    jae  .k_init
    vmulsd (%rcx,%rax,8), %xmm1, %xmm3        # beta * C[i][j]
    vmovsd %xmm3, (%rcx,%rax,8)
    inc  %rax
    jmp  .ss_scale

.k_init:
    xor  %r11d, %r11d          # k = 0
    mov  %r9, %r10             # r10 = row 0 of B

.k_loop:
    cmp  %rdx, %r11            # k < nk ?
    jae  .row_done

    # s = alpha * A[i][k]; broadcast to all lanes of ymm2
    vmulsd (%r8,%r11,8), %xmm0, %xmm3
    vbroadcastsd %xmm3, %ymm2

    # ---- C[i][j..j+3] += s * B[k][j..j+3] : vector part ----
    xor  %eax, %eax            # j = 0
.vax:
    cmp  %rbx, %rax
    jae  .sax
    vmovupd (%rcx,%rax,8), %ymm4
    vmulpd (%r10,%rax,8), %ymm2, %ymm3
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    add  $4, %rax
    jmp  .vax

    # ---- C[i][j] += s * B[k][j] : scalar tail ----
.sax:
    cmp  %rsi, %rax
    jae  .k_next
    vmulsd (%r10,%rax,8), %xmm2, %xmm4        # s * B[k][j] (low lane of ymm2/xmm2 is s)
    vaddsd (%rcx,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%rcx,%rax,8)
    inc  %rax
    jmp  .sax

.k_next:
    lea  (%r10,%rsi,8), %r10   # next row of B
    inc  %r11                  # k++
    jmp  .k_loop

.row_done:
    lea  (%rcx,%rsi,8), %rcx   # next row of C
    lea  (%r8,%rdx,8), %r8     # next row of A
    dec  %rdi
    jne  .row_loop

    pop  %rbx
    vzeroupper
    ret

    .size gemm, .-gemm
