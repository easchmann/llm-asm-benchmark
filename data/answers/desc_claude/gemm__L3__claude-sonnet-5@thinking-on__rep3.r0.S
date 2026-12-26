# gemm: C = beta*C + alpha*A*B
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# SysV AMD64 argument mapping:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B

.globl gemm
.text
gemm:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12          # r12 = ni
    mov %rsi, %r13          # r13 = nj
    mov %rdx, %r14          # r14 = nk

    mov %r13, %rbx
    shl $3, %rbx             # rbx = nj*8  (row stride of C and B, bytes)

    mov %r14, %r15
    shl $3, %r15             # r15 = nk*8  (row stride of A, bytes)

    vbroadcastsd %xmm1, %ymm3   # ymm3 = beta broadcast to all lanes

    # rcx = C row pointer, r8 = A row pointer, r9 = B base pointer
    # (already correctly placed by the calling convention)

.Louter:
    # ---- Phase 1: C[i][*] = beta * C[i][*] ----
    xor %rax, %rax           # byte offset into the row
    mov %r13, %rsi           # columns remaining
.Lscale_vec:
    cmp $4, %rsi
    jl .Lscale_tail
    vmovupd (%rcx,%rax), %ymm5
    vmulpd %ymm3, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rax)
    add $32, %rax
    sub $4, %rsi
    jmp .Lscale_vec
.Lscale_tail:
    test %rsi, %rsi
    jz .Lscale_done
.Lscale_tail_loop:
    vmovsd (%rcx,%rax), %xmm5
    vmulsd %xmm1, %xmm5, %xmm5
    vmovsd %xmm5, (%rcx,%rax)
    add $8, %rax
    dec %rsi
    jnz .Lscale_tail_loop
.Lscale_done:

    # ---- Phase 2: C[i][*] += alpha * A[i][k] * B[k][*]  for all k ----
    xor %r10, %r10           # k = 0
    mov %r9, %rdx            # Brow = B
.Lkloop:
    vmovsd (%r8,%r10,8), %xmm4      # A[i][k]
    vmulsd %xmm0, %xmm4, %xmm4      # aa = alpha * A[i][k]
    vbroadcastsd %xmm4, %ymm4       # broadcast aa to all lanes

    xor %rax, %rax           # byte offset into the row
    mov %r13, %rsi           # columns remaining
.Ljloop_vec:
    cmp $4, %rsi
    jl .Ljloop_tail
    vmovupd (%rcx,%rax), %ymm5
    vmovupd (%rdx,%rax), %ymm6
    vmulpd %ymm4, %ymm6, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rax)
    add $32, %rax
    sub $4, %rsi
    jmp .Ljloop_vec
.Ljloop_tail:
    test %rsi, %rsi
    jz .Ljloop_done
.Ljloop_tail_loop:
    vmovsd (%rcx,%rax), %xmm5
    vmovsd (%rdx,%rax), %xmm6
    vmulsd %xmm4, %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, (%rcx,%rax)
    add $8, %rax
    dec %rsi
    jnz .Ljloop_tail_loop
.Ljloop_done:

    add %rbx, %rdx           # Brow += nj*8
    inc %r10
    cmp %r14, %r10
    jl .Lkloop

    add %r15, %r8             # Arow += nk*8
    add %rbx, %rcx             # Crow += nj*8
    dec %r12
    jnz .Louter

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
