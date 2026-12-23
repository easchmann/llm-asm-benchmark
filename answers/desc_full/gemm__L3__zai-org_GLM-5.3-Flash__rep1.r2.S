# ---------------------------------------------------------------------------
# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B)
#
#   C   : ni x nj (row-major), input/output
#   A   : ni x nk (row-major)
#   B   : nk x nj (row-major)
#
#   Computes:  C = alpha * (A*B) + beta * C
#
# Algorithm (one row of C at a time, vectorized over the column dimension):
#   For each row i:
#       1) C[i,:] *= beta
#       2) for each k: C[i,:] += (alpha * A[i,k]) * B[k,:]
#   Mathematically:
#       C[i,j] = beta*C[i,j] + sum_k alpha*A[i,k]*B[k,j]
#
# Uses AVX (256-bit) instructions only (no AVX2 / AVX-512 needed).
# No external calls. All sizes handled at runtime, with scalar tails.
#
# System V AMD64 registers on entry:
#   ni   -> %rdi      alpha -> %xmm0
#   nj   -> %rsi      beta  -> %xmm1
#   nk   -> %rdx      C     -> %rcx
#   A    -> %r8       B     -> %r9
#
# Register assignment inside:
#   %rbx : start of current C row          (callee-saved)
#   %rbp : nk                              (callee-saved)
#   %r12 : remaining row count (ni)        (callee-saved)
#   %r13 : row stride in bytes (= nj * 8)  (callee-saved)
#   %rdi : k counter (per row)
#   %rdx : pointer to start of B row k     (reset to B each row)
#   %r8  : pointer to A[i,k]               (advances monotonically)
#   %r10 : walking pointer in B row (inner loop)
#   %r11 : walking pointer in C row / scaling pass
#   %rax : column counters for the loops
#   %ymm0 : alpha broadcast
#   %ymm1 : beta  broadcast
#   %ymm2 : alpha * A[i,k] broadcast
#   %ymm3, %ymm4 : scratch
# ---------------------------------------------------------------------------

    .text
    .globl gemm
    .type  gemm, @function
gemm:
    push %rbx                       # save callee-saved registers
    push %rbp
    push %r12
    push %r13

    # ---- broadcast alpha and beta into all lanes of ymm0 / ymm1 ----
    vpermilpd   $0, %xmm0, %xmm0        # xmm0 = { alpha, alpha }
    vinsertf128 $1, %xmm0, %ymm0, %ymm0 # ymm0 = all four lanes = alpha
    vpermilpd   $0, %xmm1, %xmm1        # xmm1 = { beta, beta }
    vinsertf128 $1, %xmm1, %ymm1, %ymm1 # ymm1 = all four lanes = beta
                                        # (low lane still holds beta for
                                        #  the scalar tail loop)

    mov  %rdi, %r12                 # r12 = ni (rows remaining)
    mov  %rdx, %rbp                 # rbp = nk
    mov  %rcx, %rbx                 # rbx -> C, tracks start of current row
    mov  %rsi, %r13
    shl  $3, %r13                   # r13 = nj * 8 (byte stride between rows)

# ============================ outer loop over rows i =======================
.Lrow_loop:
    # ---- pass 1: multiply the current C row by beta ----
    mov  %rbx, %r11                 # r11 -> start of C row i
    mov  %rsi, %rax                 # rax = nj (columns remaining)

.Lscale_vec:
    cmp  $4, %rax                   # 4 doubles (32 bytes) available?
    jl   .Lscale_tail
    vmovupd (%r11), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3     # C[j..j+3] *= beta
    vmovupd %ymm3, (%r11)
    add  $32, %r11
    sub  $4, %rax
    jmp  .Lscale_vec

.Lscale_tail:
    test %rax, %rax
    jz   .Lscale_done
    vmovsd (%r11), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3      # low lane of ymm1 == beta
    vmovsd %xmm3, (%r11)
    add  $8, %r11
    dec  %rax
    jnz  .Lscale_tail
.Lscale_done:

    # ---- pass 2: C[i,:] += alpha * A[i,:] * B ----
    mov  %r9,  %rdx                 # rdx -> B row k = 0   (reset per row!)
    mov  %rbp, %rdi                 # rdi = k counter      (reset per row)

.Lk_loop:
    # a = alpha * A[i,k], broadcast to all lanes of ymm2
    vbroadcastsd (%r8), %ymm2       # all lanes = A[i,k]   (AVX1, mem form)
    vmulpd  %ymm0, %ymm2, %ymm2     # all lanes = alpha * A[i,k]

    mov  %rdx, %r10                 # r10 -> B row k
    mov  %rbx, %r11                 # r11 -> C row i
    mov  %rsi, %rax                 # rax = nj

.Linner_vec:
    cmp  $4, %rax
    jl   .Linner_tail
    vmovupd (%r10), %ymm3               # B[k, j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm3         # alpha*A[i,k] * B[k,j..j+3]
    vmovupd (%r11), %ymm4               # C[i, j..j+3]
    vaddpd  %ymm3, %ymm4, %ymm4         # C += product
    vmovupd %ymm4, (%r11)
    add  $32, %r10
    add  $32, %r11
    sub  $4, %rax
    jmp  .Linner_vec

.Linner_tail:
    test %rax, %rax
    jz   .Linner_done
    vmovsd (%r10), %xmm3                # B[k,j]
    vmulsd %xmm2, %xmm3, %xmm3          # low lane of ymm2 == alpha*A[i,k]
    vmovsd (%r11), %xmm4                # C[i,j]
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%r11)
    add  $8, %r10
    add  $8, %r11
    dec  %rax
    jnz  .Linner_tail
.Linner_done:

    add  $8, %r8                    # next element A[i, k+1]
    add  %r13, %rdx                 # next row of B
    dec  %rdi
    jnz  .Lk_loop

    # ---- next row ----
    add  %r13, %rbx                 # advance C to row i+1
    dec  %r12
    jnz  .Lrow_loop

    vzeroupper                      # clear upper AVX state before returning

    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size gemm, .-gemm
