# gemm - C = alpha*A*B + beta*C, row-major, double precision
# GNU assembler (AT&T syntax), x86-64 System V, Linux
# Uses AVX/AVX2 (no AVX-512, no FMA3).

    .text
    .globl gemm
    .type  gemm, @function
gemm:
    # System V arguments:
    #   ni   -> rdi      nj   -> rsi      nk   -> rdx
    #   alpha-> xmm0     beta -> xmm1
    #   C    -> rcx      A    -> r8       B    -> r9
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # --- copy arguments to working registers ---
    mov  %rdi, %r12             # r12 = ni (i-loop counter, counts down)
    mov  %rsi, %r13             # r13 = nj
    mov  %rdx, %r14             # r14 = nk (k-loop counter reload value)
    mov  %r9,  %r15             # r15 = B base pointer
    vmovapd %xmm0, %xmm3        # xmm3 = alpha (kept for whole function)
    shl  $3, %rsi               # rsi  = nj*8 = row stride (bytes) of B and C

    # --- save beta broadcast to all lanes for the vectorized beta pass ---
    # (a plain 128-bit move would leave the upper lanes of ymm5 at zero,
    #  which would wrongly zero three of every four C elements)
    vmovapd %xmm1, %xmm5        # xmm5 = beta (low lane)
    vbroadcastsd %xmm5, %ymm5   # ymm5 = {beta,beta,beta,beta}

    # --- initialize running pointers ---
    mov  %r8,  %rbx             # rbx = running pointer to A[i][k]
    mov  %rcx, %rbp             # rbp = base pointer of current C row i

.Lrow:                          # ---- loop over rows i of C ----
    # reset B row pointer to the first row of B for this i
    mov  %r15, %r10             # r10 = base pointer of current B row k

    # ---------- pass 1: scale C row i by beta ----------
    mov  %rbp, %rcx             # rcx = walking pointer into C row
    mov  %r13, %rax
    shr  $2, %rax               # rax = floor(nj/4) vector iterations
    jz   .Lbeta_rem
.Lbeta_v:
    vmovupd (%rcx), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    add  $32, %rcx
    dec  %rax
    jnz  .Lbeta_v
.Lbeta_rem:
    mov  %r13, %rax
    and  $3, %rax               # rax = nj & 3 scalar iterations
    jz   .Lbeta_done
.Lbeta_s:
    vmovsd (%rcx), %xmm0        # xmm0 = C[i][j] (low lane)
    vmulsd %xmm5, %xmm0, %xmm0  # xmm0 *= beta
    vmovsd %xmm0, (%rcx)
    add  $8, %rcx
    dec  %rax
    jnz  .Lbeta_s
.Lbeta_done:

    # ---------- pass 2: k loop, accumulate alpha*A[i][k]*B[k][*] ----------
    mov  %r14, %r11             # r11 = nk (k-loop counter, counts down)
.Lk:
    # a = alpha * A[i][k], broadcast to all lanes
    vmovsd (%rbx), %xmm2        # xmm2 = A[i][k]
    vmulsd %xmm3, %xmm2, %xmm2  # xmm2 = a
    vbroadcastsd %xmm2, %ymm2   # ymm2 = {a,a,a,a}

    mov  %rbp, %rcx             # rcx = walking pointer into C row
    mov  %r10, %rdx             # rdx = walking pointer into B row
    mov  %r13, %rax
    shr  $2, %rax               # rax = floor(nj/4) vector iterations
    jz   .Lj_rem
.Lj_v:
    vmovupd (%rcx), %ymm0       # ymm0 = C[i][j..j+3]
    vmovupd (%rdx), %ymm1       # ymm1 = B[k][j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1 # ymm1 = a * B[k][j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0 # ymm0 += ...
    vmovupd %ymm0, (%rcx)
    add  $32, %rcx
    add  $32, %rdx
    dec  %rax
    jnz  .Lj_v
.Lj_rem:
    mov  %r13, %rax
    and  $3, %rax               # rax = nj & 3 scalar iterations
    jz   .Lj_done
.Lj_s:
    vmovsd (%rdx), %xmm0        # xmm0 = B[k][j]
    vmulsd %xmm2, %xmm0, %xmm0  # xmm0 = a * B[k][j]  (xmm2 lane0 = a)
    vmovsd (%rcx), %xmm1        # xmm1 = C[i][j]
    vaddsd %xmm0, %xmm1, %xmm1  # xmm1 = C[i][j] + a * B[k][j]
    vmovsd %xmm1, (%rcx)
    add  $8, %rcx
    add  $8, %rdx
    dec  %rax
    jnz  .Lj_s
.Lj_done:
    add  $8, %rbx               # next A element: A[i][k+1]
    add  %rsi, %r10             # next B row: B[k+1][*]
    dec  %r11
    jnz  .Lk

    # rbx has advanced nk*8 bytes during the k loop, i.e. exactly one A row,
    # so it already points at the start of row i+1 of A.
    add  %rsi, %rbp             # next C row
    dec  %r12
    jnz  .Lrow

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size gemm, . - gemm
