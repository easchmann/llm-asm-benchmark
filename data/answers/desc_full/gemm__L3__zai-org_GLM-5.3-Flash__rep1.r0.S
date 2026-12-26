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
#       C[i,:] gets multiplied by (alpha*beta) once,
#       then for each k: C[i,:] += (alpha * A[i,k]) * B[k,:]
#   Mathematically:
#       C[i,j] = alpha*beta*C[i,j] + sum_k alpha*A[i,k]*B[k,j]
#              = alpha*( beta*C[i,j] + sum_k A[i,k]*B[k,j] )
#
#   alpha is folded into the A elements at each k, so no final scaling
#   pass over C is needed.
#
# Uses AVX (256-bit FPD ops) + AVX2 for the register broadcasts.
# No AVX-512, no external calls.
#
# System V AMD64 register usage on entry:
#   ni   -> rdi      alpha -> xmm0
#   nj   -> rsi      beta  -> xmm1
#   nk   -> rdx      C     -> rcx
#   A    -> r8       B     -> r9
# ---------------------------------------------------------------------------

    .text
    .globl gemm
    .type  gemm, @function
gemm:
    push rbx                    # save callee-saved registers used below
    push r12
    push r13

    # -------- internal register assignment --------
    #   rdi : i counter        (rows of C / rows of A)
    #   rsi : nj               (row length, constant)
    #   rcx : pointer to current row of C
    #   r8  : pointer to current element A[i,k]
    #   r11 : pointer to current row k of B
    #   r12 : k counter        (nk)
    #   r13 : byte stride  = nj * 8
    #   rax : remaining column count for tail loops
    #   rbx : running pointer in C row (inner loop)
    #   r10 : running pointer in B row (inner loop)
    #   xmm0 : alpha  (must be preserved)
    #   ymm2 : broadcast of alpha * A[i,k]
    #   ymm6 : broadcast of alpha * beta
    #   ymm3, ymm4 : scratch

    mov  r12, rdx               # r12 = nk
    mov  r11, r9                # r11 = B base (row k = 0 start)
    mov  r13, rsi               # r13 = nj
    shl  r13, 3                 # r13 = nj * 8  (byte stride of rows)

    # c0 = alpha * beta, broadcast to all lanes of ymm6
    vmulsd      xmm2, xmm0, xmm1
    vbroadcastsd ymm6, xmm2     # AVX2: broadcast alpha*beta

# ============================ outer loop over rows i =======================
row_loop:
    # ---- pass 1: scale current C row by (alpha*beta) ----
    mov  rbx, rcx               # rbx -> start of C row i
    mov  rax, rsi               # rax = nj

scale_vec:
    cmp  rax, 4                 # 4 doubles (32 bytes) left?
    jl   scale_tail
    vmovupd ymm3, [rbx]
    vmulpd  ymm3, ymm3, ymm6    # C[j] *= alpha*beta
    vmovupd [rbx], ymm3
    add  rbx, 32
    sub  rax, 4
    jmp  scale_vec

scale_tail:
    test rax, rax
    jz   scale_done
    vmovsd xmm3, [rbx]
    vmulsd xmm3, xmm3, xmm6     # low lane of ymm6 == alpha*beta
    vmovsd [rbx], xmm3
    add  rbx, 8
    dec  rax
    jnz  scale_tail
scale_done:

    # ---- pass 2: accumulate alpha * A[i,:] * B rows ----
    mov  r12, rdx               # (re-)load k counter = nk
    # r11 already points at B row 0; r8 at A[i,0]

k_loop:
    # a = alpha * A[i,k], broadcast
    vmovsd      xmm3, [r8]      # A[i,k]
    vmulsd      xmm3, xmm3, xmm0        # *= alpha
    vbroadcastsd ymm2, xmm3              # AVX2: broadcast alpha*A[i,k]

    mov  rbx, rcx               # rbx -> current C row (reset)
    mov  r10, r11               # r10 -> B row k
    mov  rax, rsi               # rax = nj

inner_vec:
    cmp  rax, 4
    jl   inner_tail
    vmovupd ymm3, [r10]                 # B[k, j..j+3]
    vmulpd  ymm3, ymm3, ymm2            # a * B[k,j..]
    vmovupd ymm4, [rbx]                 # C[i, j..j+3]
    vaddpd  ymm4, ymm4, ymm3            # C += product
    vmovupd [rbx], ymm4
    add  r10, 32
    add  rbx, 32
    sub  rax, 4
    jmp  inner_vec

inner_tail:
    test rax, rax
    jz   inner_done
    vmovsd xmm3, [r10]                  # B[k,j]
    vmulsd xmm3, xmm3, xmm2             # low lane of ymm2 == alpha*A[i,k]
    vmovsd xmm4, [rbx]                  # C[i,j]
    vaddsd xmm4, xmm4, xmm3
    vmovsd [rbx], xmm4
    add  r10, 8
    add  rbx, 8
    dec  rax
    jnz  inner_tail
inner_done:

    add  r8,  8                 # next element of A[i,:]
    add  r11, r13               # next row of B
    dec  r12
    jnz  k_loop

    # ---- next row ----
    add  rcx, r13               # advance C pointer by one row (nj doubles)
    dec  rdi
    jnz  row_loop

    pop  r13
    pop  r12
    pop  rbx
    ret
    .size gemm, .-gemm
