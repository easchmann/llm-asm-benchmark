# mm2.S
#
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D);
#
# Computes:
#   tmp[i][j]   = alpha * sum_k A[i][k] * B[k][j]      (tmp: ni x nj)
#   D[i][j]     = beta * D[i][j] + sum_k tmp[i][k]*C[k][j]   (D: ni x nl)
#
# Matrices are row-major. Uses AVX2 + FMA, unaligned accesses only.

    .text
    .globl mm2
    .type mm2, @function
mm2:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $32, %rsp

    # Stack argument locations at entry (System V):
    #   [rsp+8]  = B   [rsp+16] = C   [rsp+24] = D
    # After 6 pushes + sub 32: B, C, D reside at rsp+88, rsp+96, rsp+104.
    mov  88(%rsp), %rax
    mov  %rax, 0(%rsp)          # [rsp+0]  = B
    mov  96(%rsp), %rax
    mov  %rax, 8(%rsp)          # [rsp+8]  = C
    mov  104(%rsp), %rax
    mov  %rax, 16(%rsp)         # [rsp+16] = D
    mov  %rdi, 24(%rsp)         # [rsp+24] = ni

    mov  %rsi, %rbx             # rbx = nj
    mov  %rdx, %rbp             # rbp = nk
    mov  %rcx, %r12             # r12 = nl
    xor  %r13d, %r13d           # r13 = i = 0
    mov  %r8,  %r14             # r14 = tmp base
    mov  %r9,  %r15             # r15 = A base
    vbroadcastsd %xmm0, %ymm15  # ymm15 = alpha (all lanes)
    vbroadcastsd %xmm1, %ymm14  # ymm14 = beta  (all lanes)

.Liloop:
    # rdi = tmpRow = tmp + i * nj  (byte offset i*nj*8)
    mov  %r13, %rax
    imul %rbx, %rax
    lea  (%r14,%rax,8), %rdi

    # ---- zero tmp row (nj doubles) ----
    mov  %rbx, %rcx
    shr  $2, %rcx
    mov  %rdi, %rsi
    jz   .Lzrem
    vxorps %ymm1, %ymm1, %ymm1
.Lzvec:
    vmovupd %ymm1, (%rsi)
    add  $32, %rsi
    dec  %rcx
    jnz  .Lzvec
.Lzrem:
    mov  %rbx, %rcx
    and  $3, %rcx
    jz   .Lzdone
    vxorps %xmm1, %xmm1, %xmm1
.Lzremloop:
    vmovsd %xmm1, (%rsi)
    add  $8, %rsi
    dec  %rcx
    jnz  .Lzremloop
.Lzdone:

    # ---- tmp[i][*] += A[i][k] * B[k][*] for all k ----
    # rax = A row pointer, r10 = B row pointer, r11 = k counter
    mov  %r13, %rax
    imul %rbp, %rax
    lea  (%r15,%rax,8), %rax
    mov  0(%rsp), %r10          # B row 0
    mov  %rbp, %r11
.Lkloop:
    vmovsd (%rax), %xmm2        # a = A[i][k]
    add  $8, %rax
    vbroadcastsd %xmm2, %ymm0
    mov  %rbx, %rcx
    shr  $2, %rcx
    mov  %rdi, %rsi
    jz   .Lkrem
.Lkvec:
    vmovupd (%rsi), %ymm1
    vfmadd231pd (%r10), %ymm0, %ymm1     # ymm1 += a * B[k][j..j+3]
    vmovupd %ymm1, (%rsi)
    add  $32, %rsi
    add  $32, %r10
    dec  %rcx
    jnz  .Lkvec
.Lkrem:
    mov  %rbx, %rcx
    and  $3, %rcx
    jz   .Lknext
.Lkremloop:
    vmovsd (%rsi), %xmm1
    vfmadd231sd (%r10), %xmm0, %xmm1     # xmm1 += a * B[k][j]
    vmovsd %xmm1, (%rsi)
    add  $8, %rsi
    add  $8, %r10
    dec  %rcx
    jnz  .Lkremloop
.Lknext:
    # r10 now points exactly at the next row of B
    dec  %r11
    jnz  .Lkloop

    # ---- tmp[i][*] *= alpha ----
    mov  %rdi, %rsi
    mov  %rbx, %rcx
    shr  $2, %rcx
    jz   .Ltsrem
.Ltsvec:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm15, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    add  $32, %rsi
    dec  %rcx
    jnz  .Ltsvec
.Ltsrem:
    mov  %rbx, %rcx
    and  $3, %rcx
    jz   .Ltsdone
.Ltsremloop:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm15, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    add  $8, %rsi
    dec  %rcx
    jnz  .Ltsremloop
.Ltsdone:

    # ---- D[i][*] = beta * D[i][*] + tmp[i][*] * C[*][j] ----
    # r9 = D row pointer
    mov  16(%rsp), %rax         # D base
    mov  %r13, %r8
    imul %r12, %r8
    lea  (%rax,%r8,8), %r9      # Drow = D + i*nl*8

    # scale D row by beta
    mov  %r9, %rsi
    mov  %r12, %rcx
    shr  $2, %rcx
    jz   .Ldsrem
.Ldsvec:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm14, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    add  $32, %rsi
    dec  %rcx
    jnz  .Ldsvec
.Ldsrem:
    mov  %r12, %rcx
    and  $3, %rcx
    jz   .Ldsdone
.Ldsremloop:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm14, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    add  $8, %rsi
    dec  %rcx
    jnz  .Ldsremloop
.Ldsdone:

    # accumulate tmp[i][k] * C[k][*] into D row
    # rax = tmpRow, r10 = C row pointer, r11 = k counter, rsi = D row
    mov  %rbx, %r11
    mov  %rdi, %rax
    mov  8(%rsp), %r10          # C row 0
    mov  %r9, %rsi
.Lcloop:
    vmovsd (%rax), %xmm2        # t = tmp[i][k]
    add  $8, %rax
    vbroadcastsd %xmm2, %ymm0
    mov  %r12, %rcx
    shr  $2, %rcx
    jz   .Lcrem
.Lcvec:
    vmovupd (%rsi), %ymm1
    vfmadd231pd (%r10), %ymm0, %ymm1     # ymm1 += t * C[k][j..j+3]
    vmovupd %ymm1, (%rsi)
    add  $32, %rsi
    add  $32, %r10
    dec  %rcx
    jnz  .Lcvec
.Lcrem:
    mov  %r12, %rcx
    and  $3, %rcx
    jz   .Lcnext
.Lcremloop:
    vmovsd (%rsi), %xmm1
    vfmadd231sd (%r10), %xmm0, %xmm1     # xmm1 += t * C[k][j]
    vmovsd %xmm1, (%rsi)
    add  $8, %rsi
    add  $8, %r10
    dec  %rcx
    jnz  .Lcremloop
.Lcnext:
    # r10 now points exactly at the next row of C
    dec  %r11
    jnz  .Lcloop

    inc  %r13
    cmp  24(%rsp), %r13         # i < ni ?
    jb   .Liloop

    vzeroupper
    add  $32, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size mm2, .-mm2
