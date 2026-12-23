# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C[i][j] = beta*C[i][j] + sum_k alpha*A[i][k]*B[k][j]
#
# GNU as, AT&T syntax, x86-64 SysV.  Uses only AVX (VEX-encoded) + SSE scalar.
#
# Register plan:
#   rbx  = nj                    (row length in doubles)
#   rbp  = nj*8                  (C and B row stride in bytes)
#   r10  = nj & ~3               (doubles handled by the 4-wide vector loops)
#   r11  = nk*8                  (A row stride in bytes)
#   r12  = outer i loop counter
#   r13  = current C row pointer (advanced by rbp per row)
#   r14  = current A element pointer (advanced by 8 per k, self-advances to
#          the next row of A)
#   r15  = k loop counter (reset to nk at the top of each row)
#   r9   = B base, never clobbered (rdx is reloaded from it per row)
#   rax  = running C row pointer, rdx = running B row pointer, rcx = loop count
#   ymm1 = beta broadcast, xmm1 = beta scalar
#   ymm3 = alpha*A[i][k] broadcast, xmm3 = same scalar in the low lane
#   ymm4 = C vector load/accumulator, ymm5 = B vector load,
#   xmm2 = alpha*A[i][k] scalar

    .text
    .globl gemm
    .type gemm, @function
gemm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp                  # keep rsp 16-byte aligned; [rsp] = scratch
                                  # slot for scalar->vector broadcasts

    # rdi=ni  rsi=nj  rdx=nk  xmm0=alpha  xmm1=beta  rcx=C  r8=A  r9=B
    mov  %rsi, %rbx               # rbx = nj
    mov  %rsi, %rbp
    shl  $3, %rbp                 # rbp = nj*8 (C row stride)
    mov  %rsi, %r10
    and  $-4, %r10                # r10 = nj & ~3  (vector-loop element count)
    mov  %rdx, %r11
    shl  $3, %r11                 # r11 = nk*8 (A row stride)
    mov  %rdi, %r12               # r12 = i loop counter (counts down)
    mov  %rcx, %r13               # r13 = C
    mov  %r8, %r14                # r14 = A

    # ymm1 = beta broadcast to all lanes (xmm1 still holds beta for the tail)
    vmovsd %xmm1, (%rsp)
    vbroadcastsd (%rsp), %ymm1

.Lrow:
    # reset per-row state
    mov  %r11, %r15
    shr  $3, %r15                 # r15 = nk (k loop counter, counts down)
    mov  %r9, %rdx                # rdx = B base, walks one row per k iter

    # ---------- pass 1: C[i][j] *= beta ----------
    mov  %r13, %rax
    mov  %r10, %rcx
    jrcxz .Lbeta_tail
.Lbeta_vec:
    vmovupd (%rax), %ymm4
    vmulpd %ymm1, %ymm4, %ymm4
    vmovupd %ymm4, (%rax)
    add  $32, %rax
    sub  $4, %rcx
    jnz  .Lbeta_vec
.Lbeta_tail:
    mov  %rbx, %rcx
    sub  %r10, %rcx               # rcx = nj mod 4 scalar elements
    jrcxz .Lk
.Lbeta_scalar:
    vmovsd (%rax), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%rax)
    add  $8, %rax
    dec  %rcx
    jnz  .Lbeta_scalar

    # ---------- pass 2: k loop over the row ----------
.Lk:
    # s = alpha * A[i][k], broadcast to all lanes of ymm3
    vmovsd (%r14), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%rsp)
    vbroadcastsd (%rsp), %ymm3

    mov  %r13, %rax               # rax = current C row
    mov  %r10, %rcx
    jrcxz .Lk_tail
.Lk_vec:
    vmovupd (%rax), %ymm4         # C
    vmovupd (%rdx), %ymm5         # B
    vmulpd %ymm3, %ymm5, %ymm5    # B * s
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rax)
    add  $32, %rax
    add  $32, %rdx
    sub  $4, %rcx
    jnz  .Lk_vec
.Lk_tail:
    mov  %rbx, %rcx
    sub  %r10, %rcx               # rcx = nj mod 4 scalar elements
    jrcxz .Lk_next
.Lk_scalar:
    vmovsd (%rdx), %xmm4          # B[k][j]   (low lane of ymm3 holds s)
    vmulsd %xmm3, %xmm4, %xmm4
    vaddsd (%rax), %xmm4, %xmm4   # += C[i][j]
    vmovsd %xmm4, (%rax)          # store back
    add  $8, %rdx
    add  $8, %rax
    dec  %rcx
    jnz  .Lk_scalar

.Lk_next:
    # rdx has advanced by exactly nj*8 bytes this k iteration (one full B row),
    # so it is ready for the next k with no fix-up.
    add  $8, %r14                 # next A element (also self-advances rows)
    dec  %r15
    jz   1f                       # (safe long-distance loop back-edge)
    jmp  .Lk
1:
    # row i finished: advance C row pointer; r14 already points at row i+1 of A
    add  %rbp, %r13
    dec  %r12
    jz   .Ldone
    jmp  .Lrow

.Ldone:
    vzeroupper                    # avoid SSE/AVX transition in the caller
    add  $8, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size gemm, . - gemm
