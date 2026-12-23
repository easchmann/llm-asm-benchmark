# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C,
#           const double *A, const double *B)
# C = alpha*A*B + beta*C, row-major, System V x86-64, GNU AS, AT&T syntax.
# Uses AVX/AVX2/FMA (no AVX-512), SSE2 scalar for remainders.
#
# Register usage:
#   r13 = ni (row counter)        rbx = nj*8 (row byte stride of B and C)
#   r14 = nk*8                    r15 = B base       r12 = running A row ptr
#   r10 = running C row ptr       r8  = running B row ptr (k loop)
#   r9  = k counter               r11 = byte offset in row   rax = block limit
#   xmm4 = alpha (scalar, whole function)          ymm3 = beta broadcast
#     (beta is read back from the low lane xmm3 in the scalar beta tail;
#      xmm1 must NOT be used for beta because the k-loop clobbers ymm1)
#   ymm0/y1m1/ymm2/ymm6 = loop temporaries

    .text
    .globl gemm
    .type gemm, @function
gemm:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # rdi=ni  rsi=nj  rdx=nk  rcx=C  r8=A  r9=B  xmm0=alpha  xmm1=beta
    mov  %rdi, %r13          # r13 = ni (row counter)
    mov  %rsi, %rbx
    shl  $3,   %rbx          # rbx = nj*8 = byte stride of a row of B and C
    mov  %rdx, %r14
    shl  $3,   %r14          # r14 = nk*8 = byte stride of a row of A
    mov  %r9,  %r15          # r15 = B base pointer
    mov  %r8,  %r12          # r12 = A row pointer (running)
    mov  %rcx, %r10          # r10 = C row pointer (running)
    movsd %xmm0, %xmm4       # xmm4 = alpha scalar (kept whole function)
    vbroadcastsd %xmm1, %ymm3 # ymm3 = beta broadcast (low lane xmm3 = beta)

.Lrow:
    # ---- (1) beta pass: C[i][*] *= beta ----
    xor  %r11, %r11          # r11 = byte offset into the row
    lea  -32(%rbx), %rax     # rax = limit for full 32-byte blocks
.Lbvec:
    cmp  %rax, %r11
    jg   .Lbtail
    vmovupd (%r10,%r11), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%r11)
    add  $32, %r11
    jmp  .Lbvec
.Lbtail:
    cmp  %rbx, %r11
    jge  .Lbdone
    movsd (%r10,%r11), %xmm6
    mulsd %xmm3, %xmm6       # * beta (low lane of ymm3; xmm1 is unsafe)
    movsd %xmm6, (%r10,%r11)
    add  $8, %r11
    jmp  .Lbtail
.Lbdone:

    # ---- (2) k loop: C[i][*] += (alpha*A[i][k]) * B[k][*] ----
    mov  %rdx, %r9           # r9 = k counter = nk
    mov  %r15, %r8           # r8 = current B row pointer
.Lk:
    movsd (%r12), %xmm2      # A[i][k]
    mulsd %xmm4, %xmm2       # xmm2 = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2 # broadcast scaled A element

    xor  %r11, %r11
.Lkvec:
    cmp  %rax, %r11
    jg   .Lktail
    vmovupd (%r8,%r11),  %ymm1   # B[k][j..j+3]
    vmovupd (%r10,%r11), %ymm0   # C[i][j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0  # ymm0 += ymm1 * ymm2
    vmovupd %ymm0, (%r10,%r11)
    add  $32, %r11
    jmp  .Lkvec
.Lktail:
    cmp  %rbx, %r11
    jge  .Lkend
    movsd (%r8,%r11), %xmm6
    mulsd %xmm2, %xmm6       # B[k][j] * (alpha*A[i][k])
    addsd (%r10,%r11), %xmm6 # + C[i][j]
    movsd %xmm6, (%r10,%r11)
    add  $8, %r11
    jmp  .Lktail
.Lkend:
    add  %rbx, %r8           # next B row
    add  $8,   %r12          # next A element (A[i+1][0] after full k loop)
    dec  %r9
    jnz  .Lk

    # ---- (3) next C row ----
    add  %rbx, %r10          # next C row (A row pointer already advanced nk*8)
    dec  %r13
    jnz  .Lrow

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size gemm, .-gemm
