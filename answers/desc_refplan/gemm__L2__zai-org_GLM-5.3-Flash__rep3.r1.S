# gemm(ni, nj, nk, alpha, beta, C, A, B):  C = alpha*A*B + beta*C
# A: ni x nk, B: nk x nj, C: ni x nj, all row-major doubles.
# GNU assembler, AT&T syntax, System V AMD64.

    .text
    .globl gemm
gemm:
    # ni -> rdi, nj -> rsi, nk -> rdx, alpha -> xmm0, beta -> xmm1,
    # C -> rcx, A -> r8, B -> r9
    push %rbx
    mov  %rsi, %rbx
    and  $-4, %rbx              # rbx = nj & -4 : exclusive bound of vector part over columns
    vbroadcastsd %xmm1, %ymm5   # ymm5 = beta broadcast

.Lrow:                          # one row i of C per iteration
    # ---- C row scaled by beta : vector part, j in [0, nj&-4) step 4 ----
    xor  %eax, %eax
.Lscale_vec:
    cmp  %rbx, %rax             # rax - rbx ; exit when j >= nj&-4
    jae  .Lscale_scalar
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    add  $4, %rax
    jmp  .Lscale_vec
.Lscale_scalar:                 # ---- scalar part, j in [nj&-4, nj) ----
    cmp  %rsi, %rax             # rax - rsi ; exit when j >= nj   (FIXED operand order)
    jae  .Lkinit
    vmovsd (%rcx,%rax,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vmovsd %xmm3, (%rcx,%rax,8)
    add  $1, %rax
    jmp  .Lscale_scalar

.Lkinit:
    xor  %r11, %r11             # k = 0
    mov  %r9, %r10              # r10 = row k of B
.Lkloop:
    cmp  %rdx, %r11             # r11 - rdx ; exit when k >= nk
    jae  .Lkdone
    # s = alpha * A[i][k], broadcast to all lanes
    vmovsd (%r8,%r11,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2
    # ---- C[i][j..] += s * B[k][j..] : vector part, j in [0, nj&-4) step 4 ----
    xor  %eax, %eax
.Lkvec:
    cmp  %rbx, %rax             # rax - rbx ; exit when j >= nj&-4
    jae  .Lkscalar
    vmovupd (%rcx,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    add  $4, %rax
    jmp  .Lkvec
.Lkscalar:                      # ---- scalar part, j in [nj&-4, nj) ----
    cmp  %rsi, %rax             # rax - rsi ; exit when j >= nj   (FIXED operand order)
    jae  .Lknext
    vmovsd (%r10,%rax,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vaddsd (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd %xmm3, (%rcx,%rax,8)
    add  $1, %rax
    jmp  .Lkscalar
.Lknext:
    lea  (%r10,%rsi,8), %r10    # B row += 8*nj
    add  $1, %r11
    jmp  .Lkloop
.Lkdone:
    lea  (%rcx,%rsi,8), %rcx    # C row += 8*nj
    lea  (%r8,%rdx,8), %r8      # A row += 8*nk
    sub  $1, %rdi
    jne  .Lrow

    pop  %rbx
    vzeroupper
    ret
