# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C[i,j] = alpha * sum_k A[i,k]*B[k,j] + beta * C[i,j]
#
# GNU as, AT&T syntax, x86-64 Linux, System V ABI. Uses AVX (256-bit)
# for 4-wide column chunks plus a scalar (VEX-encoded SSE2) tail.
# No FMA, no AVX-512, no function calls.
#
# IMPORTANT: B is the 7th argument, located at 8(%rsp) on ENTRY,
# i.e. ABOVE the return address. It must be fetched before (or with
# adjusted offset after) the register pushes. Here it is loaded into
# the caller-saved scratch register %rax before any push, then moved
# into %r15 after the prologue.

.text
.globl gemm
.type gemm, @function
gemm:
    # Integer args: rdi=ni, rsi=nj, rdx=nk, r8=C, r9=A
    # Double args: xmm0=alpha, xmm1=beta
    # B is the first stack argument: 8(%rsp) at function entry.
    mov  8(%rsp), %rax          # fetch B *before* pushing (rax is caller-saved)

    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rax, %r15             # r15 = B (base pointer)
    mov  %rsi, %r14             # r14 = nj
    mov  %rdx, %rbp             # rbp = nk
    mov  %rdi, %rbx             # rbx = ni (row counter)

    mov  %r14, %r10
    and  $-4, %r10              # r10 = n4 = nj & ~3 (vector column count)
    mov  %r14, %r11
    shl  $3, %r11               # r11 = B row stride in bytes (nj*8)
    mov  %r14, %rdi
    sub  %r10, %rdi             # rdi = nj - n4 (remainder columns, 0..3)

    vbroadcastsd %xmm1, %ymm3   # ymm3 = beta (all lanes; low lane = scalar)
    vbroadcastsd %xmm0, %ymm5   # ymm5 = alpha (all lanes; low lane = scalar)

    xor  %r12d, %r12d           # r12 = &A[0,0]
    add  %r9, %r12
    xor  %r13d, %r13d           # r13 = &C[0,0]
    add  %r8, %r13

.Li_loop:                       # ---- outer loop over rows i (rbx = count) ----
    mov  %r13, %rsi             # rsi = C row pointer (column 0)
    mov  %r15, %rdx             # rdx = B chunk base pointer (column 0)
    mov  %r10, %r9
    shr  $2, %r9                # r9 = number of 4-column chunks
    test %r9, %r9
    je   .Ltail

.Lchunk_loop:                   # ---- middle loop over j chunks of 4 columns ----
    vmovupd (%rsi), %ymm0       # load C[i, j..j+3]
    vmulpd  %ymm3, %ymm0, %ymm0 # ymm0 = beta * C
    vxorpd  %ymm1, %ymm1, %ymm1 # sum = 0
    mov  %r12, %rax             # rax = A[i,k] pointer (k = current)
    mov  %rdx, %r8              # r8 = B[k, j] pointer
    mov  %rbp, %rcx             # rcx = k counter

.Lk_loop:                       # ---- inner loop over k ----
    vbroadcastsd (%rax), %ymm2  # ymm2 = A[i,k] in all 4 lanes
    vmulpd  (%r8), %ymm2, %ymm4 # ymm4 = A[i,k] * B[k, j..j+3]
    vaddpd  %ymm4, %ymm1, %ymm1 # sum += ymm4
    add  $8, %rax               # next A element (row i, stride 8 bytes)
    add  %r11, %r8              # next B row (stride nj*8 bytes)
    dec  %rcx
    jnz  .Lk_loop

    vmulpd  %ymm5, %ymm1, %ymm1 # sum *= alpha (once per chunk)
    vaddpd  %ymm1, %ymm0, %ymm0 # beta*C + alpha*sum
    vmovupd %ymm0, (%rsi)       # store 4 updated C values
    add  $32, %rsi              # next C chunk in row i
    add  $32, %rdx              # next B chunk in row 0
    dec  %r9
    jnz  .Lchunk_loop

.Ltail:                         # ---- scalar tail: r = nj - n4 columns ----
    test %rdi, %rdi
    je   .Lnext_row
    mov  %rdi, %r9              # r9 = remaining column count

.Ltail_loop:
    vmovsd (%rsi), %xmm0        # scalar C[i,j]
    vmulsd %xmm3, %xmm0, %xmm0  # beta * C[i,j]
    vxorpd %xmm1, %xmm1, %xmm1  # sum = 0
    mov  %r12, %rax
    mov  %rdx, %r8
    mov  %rbp, %rcx

.Lk_loop_tail:
    vmovsd (%rax), %xmm2        # A[i,k]
    vmulsd (%r8), %xmm2, %xmm2  # * B[k,j]
    vaddsd %xmm2, %xmm1, %xmm1  # sum += ...
    add  $8, %rax
    add  %r11, %r8
    dec  %rcx
    jnz  .Lk_loop_tail

    vmulsd %xmm5, %xmm1, %xmm1  # sum *= alpha
    vaddsd %xmm1, %xmm0, %xmm0  # + beta*C
    vmovsd %xmm0, (%rsi)        # store C[i,j]
    add  $8, %rsi               # next C element
    add  $8, %rdx               # next B column (row 0)
    dec  %r9
    jnz  .Ltail_loop

.Lnext_row:
    lea  (%r12,%rbp,8), %r12    # A row pointer += nk*8 (next row)
    lea  (%r13,%r14,8), %r13    # C row pointer += nj*8
    dec  %rbx
    jnz  .Li_loop

    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
.size gemm, .-gemm
