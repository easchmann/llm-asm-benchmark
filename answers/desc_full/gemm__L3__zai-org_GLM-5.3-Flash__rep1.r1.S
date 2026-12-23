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
# Algorithm (row of C at a time, vectorized over the j/column dimension):
#   For each row i:
#       C[i,:] is multiplied by (alpha*beta) once,
#       then for each k: C[i,:] += (alpha * A[i,k]) * B[k,:]
#   Mathematically:
#       C[i,j] = alpha*beta*C[i,j] + sum_k alpha*A[i,k]*B[k,j]
#              = alpha*( beta*C[i,j] + sum_k A[i,k]*B[k,j] )
#
#   alpha is folded into the A elements at each k, so no final scaling
#   pass over C is needed.
#
# Uses AVX (256-bit FP ops) + AVX2 broadcast instructions.
# No AVX-512, no external calls.
#
# System V AMD64 register usage on entry:
#   ni   -> %rdi      alpha -> %xmm0
#   nj   -> %rsi      beta  -> %xmm1
#   nk   -> %rdx      C     -> %rcx
#   A    -> %r8       B     -> %r9
# ---------------------------------------------------------------------------

    .text
    .globl gemm
    .type  gemm, @function
gemm:
    push %rbx                   # save callee-saved registers used below
    push %r12
    push %r13

    # -------- internal register assignment --------
    #   %rdi : i counter        (rows of C / rows of A)
    #   %rsi : nj               (row length, constant)
    #   %rcx : pointer to current row of C
    #   %r8  : pointer to current element A[i,k]
    #   %r11 : pointer to current row k of B
    #   %r12 : k counter        (nk)
    #   %r13 : byte stride  = nj * 8
    #   %rax : remaining column count for tail loops
    #   %rbx : running pointer in C row (inner loop)
    #   %r10 : running pointer in B row (inner loop)
    #   %xmm0 : alpha  (must be preserved)
    #   %ymm2 : broadcast of alpha * A[i,k]
    #   %ymm6 : broadcast of alpha * beta
    #   %ymm3, %ymm4 : scratch

    mov  %rdx, %r12             # r12 = nk
    mov  %r9,  %r11             # r11 = B base (row k = 0 start)
    mov  %rsi, %r13             # r13 = nj
    shl  $3, %r13               # r13 = nj * 8  (byte stride of rows)

    # alpha * beta, broadcast to all lanes of ymm6
    vmulsd      %xmm1, %xmm0, %xmm2     # xmm2 = alpha*beta
    vbroadcastsd %xmm2, %ymm6           # AVX2: broadcast to all lanes

# ============================ outer loop over rows i =======================
row_loop:
    # ---- pass 1: scale current C row by (alpha*beta) ----
    mov  %rcx, %rbx             # rbx -> start of C row i
    mov  %rsi, %rax             # rax = nj

scale_vec:
    cmp  $4, %rax               # 4 doubles (32 bytes) left?
    jl   scale_tail
    vmovupd (%rbx), %ymm3
    vmulpd  %ymm6, %ymm3, %ymm3     # C[j] *= alpha*beta
    vmovupd %ymm3, (%rbx)
    add  $32, %rbx
    sub  $4, %rax
    jmp  scale_vec

scale_tail:
    test %rax, %rax
    jz   scale_done
    vmovsd (%rbx), %xmm3
    vmulsd %xmm6, %xmm3, %xmm3      # low lane of ymm6 == alpha*beta
    vmovsd %xmm3, (%rbx)
    add  $8, %rbx
    dec  %rax
    jnz  scale_tail
scale_done:

    # ---- pass 2: accumulate alpha * A[i,:] * B rows ----
    mov  %rdx, %r12             # (re-)load k counter = nk
    # r11 already points at B row 0; r8 at A[i,0]

k_loop:
    # a = alpha * A[i,k], broadcast
    vmovsd      (%r8), %xmm3    # A[i,k]
    vmulsd      %xmm0, %xmm3, %xmm3     # *= alpha
    vbroadcastsd %xmm3, %ymm2           # AVX2: broadcast alpha*A[i,k]

    mov  %rcx, %rbx             # rbx -> current C row (reset)
    mov  %r11, %r10             # r10 -> B row k
    mov  %rsi, %rax             # rax = nj

inner_vec:
    cmp  $4, %rax
    jl   inner_tail
    vmovupd (%r10), %ymm3               # B[k, j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm3         # a * B[k,j..]
    vmovupd (%rbx), %ymm4               # C[i, j..j+3]
    vaddpd  %ymm3, %ymm4, %ymm4         # C += product
    vmovupd %ymm4, (%rbx)
    add  $32, %r10
    add  $32, %rbx
    sub  $4, %rax
    jmp  inner_vec

inner_tail:
    test %rax, %rax
    jz   inner_done
    vmovsd (%r10), %xmm3                # B[k,j]
    vmulsd %xmm2, %xmm3, %xmm3          # low lane of ymm2 == alpha*A[i,k]
    vmovsd (%rbx), %xmm4                # C[i,j]
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%rbx)
    add  $8, %r10
    add  $8, %rbx
    dec  %rax
    jnz  inner_tail
inner_done:

    add  $8, %r8                # next element of A[i,:]
    add  %r13, %r11             # next row of B
    dec  %r12
    jnz  k_loop

    # ---- next row ----
    add  %r13, %rcx             # advance C pointer by one row (nj doubles)
    dec  %rdi
    jnz  row_loop

    vzeroupper                  # clear upper AVX state before returning

    pop  %r13
    pop  %r12
    pop  %rbx
    ret
    .size gemm, .-gemm
