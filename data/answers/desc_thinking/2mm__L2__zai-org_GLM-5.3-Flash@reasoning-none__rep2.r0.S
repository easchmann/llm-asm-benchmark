/* call-id: 230258 */
# ---------------------------------------------------------------------------
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D);
#
#   tmp = alpha * A * B        (ni x nk) * (nk x nj)
#   D   = tmp * C + beta * D   (ni x nj) * (nj x nl)
#
# System V AMD64: rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta
#                 r8=tmp r9=A   stack: B, C, D
#
# tmp/D/A/... are row-major, element (i,j) of an m-column matrix
# is at byte offset (i*m + j)*8.
#
# Step 1 (tmp = alpha*A*B): for each row i of A, sweep k over the row,
# broadcasting A[i][k] and fusing it with the 4/8/16-wide chunks of B's
# k-th row; results scaled by alpha and written to row i of tmp.
#
# Step 2 (D = beta*D + tmp*C): same pattern sweeping j2 over tmp row i,
# broadcasting tmp[i][j2], fusing with chunks of C's j2-th row, adding
# beta*D and storing back into D.
#
# Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
# ymm0/ymm1 are never written so that alpha (xmm0) and beta (xmm1)
# stay alive; accumulators live in ymm8..ymm11.
# ---------------------------------------------------------------------------

    .text
    .globl mm2
    .type mm2, @function
    .p2align 4
mm2:
    mov  8(%rsp), %r10                  # r10 = B
    mov  16(%rsp), %r11                 # r11 = C
    mov  24(%rsp), %rax                 # rax = D
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %r8                            # stash tmp base pointer
    mov  %rdi, %r12                     # ni
    mov  %rsi, %r13                     # nj
    mov  %rdx, %r14                     # nk
    mov  %rcx, %r15                     # nl
    mov  %r9, %rbx                      # rbx = current A row (running)
    mov  %r8, %rbp                      # rbp = current tmp row (running)
    imul $8, %r13, %r9                  # r9 = nj*8 : stride of B rows
    mov  %r12, %r8                      # r8 = row counter (ni iterations)
    vbroadcastsd %xmm0, %ymm6           # alpha in every lane
    vbroadcastsd %xmm1, %ymm4           # beta in every lane

# ============================ tmp = alpha*(A*B) ===========================
.Li1:
    mov  %r13, %rsi                     # columns still to do = nj
    mov  %rbp, %rdi                     # rdi = current tmp element (running)

.Lblk16a:
    cmp  $16, %rsi
    jl   .Lblk8a
.Lblk16ab:
    vxorpd %ymm8, %ymm8, %ymm8          # 4 independent accumulators
    vxorpd %ymm9, %ymm9, %ymm9
    vxorpd %ymm10, %ymm10, %ymm10
    vxorpd %ymm11, %ymm11, %ymm11
    mov  %rdi, %rdx                     # j*8 bytes into the row ...
    sub  %rbp, %rdx
    add  %r10, %rdx                     # rdx = &B[0][j]
    xor  %ecx, %ecx                     # k = 0
.Lk16a:
    vbroadcastsd (%rbx,%rcx,8), %ymm2   # A[i][k]
    vmovupd (%rdx), %ymm3               # B[k][j .. j+3]
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm8, %ymm8
    vmovupd 32(%rdx), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm9, %ymm9
    vmovupd 64(%rdx), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm10, %ymm10
    vmovupd 96(%rdx), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm11, %ymm11
    add  %r9, %rdx                      # next B row
    inc  %rcx
    cmp  %r14, %rcx                     # k < nk ?
    jl   .Lk16a
    vmulpd %ymm6, %ymm8, %ymm8          # * alpha
    vmulpd %ymm6, %ymm9, %ymm9
    vmulpd %ymm6, %ymm10, %ymm10
    vmulpd %ymm6, %ymm11, %ymm11
    vmovupd %ymm8, (%rdi)
    vmovupd %ymm9, 32(%rdi)
    vmovupd %ymm10, 64(%rdi)
    vmovupd %ymm11, 96(%rdi)
    add  $128, %rdi
    sub  $16, %rsi
    cmp  $16, %rsi
    jge  .Lblk16ab

.Lblk8a:
    cmp  $8, %rsi
    jl   .Lblk4a
.Lblk8ab:
    vxorpd %ymm8, %ymm8, %ymm8
    vxorpd %ymm9, %ymm9, %ymm9
    mov  %rdi, %rdx
    sub  %rbp, %rdx
    add  %r10, %rdx                     # rdx = &B[0][j]
    xor  %ecx, %ecx
.Lk8a:
    vbroadcastsd (%rbx,%rcx,8), %ymm2   # A[i][k]
    vmovupd (%rdx), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm8, %ymm8
    vmovupd 32(%rdx), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm9, %ymm9
    add  %r9, %rdx
    inc  %rcx
    cmp  %r14, %rcx
    jl   .Lk8a
    vmulpd %ymm6, %ymm8, %ymm8
    vmulpd %ymm6, %ymm9, %ymm9
    vmovupd %ymm8, (%rdi)
    vmovupd %ymm9, 32(%rdi)
    add  $64, %rdi
    sub  $8, %rsi
    cmp  $8, %rsi
    jge  .Lblk8ab

.Lblk4a:
    cmp  $4, %rsi
    jl   .Ltaila
.Lblk4ab:
    vxorpd %ymm8, %ymm8, %ymm8
    mov  %rdi, %rdx
    sub  %rbp, %rdx
    add  %r10, %rdx                     # rdx = &B[0][j]
    xor  %ecx, %ecx
.Lk4a:
    vbroadcastsd (%rbx,%rcx,8), %ymm2   # A[i][k]
    vmovupd (%rdx), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm8, %ymm8
    add  %r9, %rdx
    inc  %rcx
    cmp  %r14, %rcx
    jl   .Lk4a
    vmulpd %ymm6, %ymm8, %ymm8
    vmovupd %ymm8, (%rdi)
    add  $32, %rdi
    sub  $4, %rsi

.Ltaila:                                # 1..3 columns left, scalar
    test %rsi, %rsi
    jz   .Lrowenda
.Ltaila1:
    mov  %rdi, %rdx                     # j*8 bytes into row ...
    sub  %rbp, %rdx
    add  %r10, %rdx                     # rdx = &B[0][j]
    xor  %ecx, %ecx
    vxorpd %xmm2, %xmm2, %xmm2
.Lkta:
    vmovsd (%rbx,%rcx,8), %xmm3         # A[i][k]
    vmulsd (%rdx), %xmm3, %xmm3         #     * B[k][j]
    vaddsd %xmm3, %xmm2, %xmm2
    add  %r9, %rdx
    inc  %rcx
    cmp  %r14, %rcx
    jl   .Lkta
    vmulsd %xmm0, %xmm2, %xmm2          # * alpha
    vmovsd %xmm2, (%rdi)
    add  $8, %rdi
    dec  %rsi
    jnz  .Ltaila1
.Lrowenda:
    lea  (%rbx,%r14,8), %rbx            # next A row
    lea  (%rbp,%r13,8), %rbp            # next tmp row
    dec  %r8
    jnz  .Li1

# ====================== D = beta*D + tmp*C ================================
    imul $8, %r15, %r9                  # r9 = nl*8 : stride of C/D rows
    mov  (%rsp), %rbx                   # rbx = tmp base pointer
    mov  %rax, %rbp                     # rbp = current D row (running)
    mov  %r12, %r8                      # row counter (ni iterations)
.Li2:
    mov  %r15, %rsi                     # columns still to do = nl
    mov  %rbp, %rdi                     # rdi = current D element (running)

.Lblk16b:
    cmp  $16, %rsi
    jl   .Lblk8b
.Lblk16bb:
    vxorpd %ymm8, %ymm8, %ymm8
    vxorpd %ymm9, %ymm9, %ymm9
    vxorpd %ymm10, %ymm10, %ymm10
    vxorpd %ymm11, %ymm11, %ymm11
    mov  %rbx, %rdx                     # rdx = &tmp[i][0] (j2 = 0)
    mov  %rdi, %rax                     # j*8 bytes into D row ...
    sub  %rbp, %rax
    add  %r11, %rax                     # rax = &C[0][j]
    xor  %ecx, %ecx                     # j2 = 0
.Lk16b:
    vbroadcastsd (%rdx), %ymm2          # tmp[i][j2]
    vmovupd (%rax), %ymm3               # C[j2][j .. j+3]
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm8, %ymm8
    vmovupd 32(%rax), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm9, %ymm9
    vmovupd 64(%rax), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm10, %ymm10
    vmovupd 96(%rax), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm11, %ymm11
    add  $8, %rdx
    add  %r9, %rax                      # next C row
    inc  %rcx
    cmp  %r13, %rcx                     # j2 < nj ?
    jl   .Lk16b
    vmovupd (%rdi), %ymm3               # beta*D + acc
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm8, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi)
    vmovupd 32(%rdi), %ymm3
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm9, %ymm3, %ymm3
    vmovupd %ymm3, 32(%rdi)
    vmovupd 64(%rdi), %ymm3
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm10, %ymm3, %ymm3
    vmovupd %ymm3, 64(%rdi)
    vmovupd 96(%rdi), %ymm3
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm11, %ymm3, %ymm3
    vmovupd %ymm3, 96(%rdi)
    add  $128, %rdi
    sub  $16, %rsi
    cmp  $16, %rsi
    jge  .Lblk16bb

.Lblk8b:
    cmp  $8, %rsi
    jl   .Lblk4b
.Lblk8bb:
    vxorpd %ymm8, %ymm8, %ymm8
    vxorpd %ymm9, %ymm9, %ymm9
    mov  %rbx, %rdx
    mov  %rdi, %rax
    sub  %rbp, %rax
    add  %r11, %rax                     # rax = &C[0][j]
    xor  %ecx, %ecx
.Lk8b:
    vbroadcastsd (%rdx), %ymm2
    vmovupd (%rax), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm8, %ymm8
    vmovupd 32(%rax), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm9, %ymm9
    add  $8, %rdx
    add  %r9, %rax
    inc  %rcx
    cmp  %r13, %rcx
    jl   .Lk8b
    vmovupd (%rdi), %ymm3
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm8, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi)
    vmovupd 32(%rdi), %ymm3
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm9, %ymm3, %ymm3
    vmovupd %ymm3, 32(%rdi)
    add  $64, %rdi
    sub  $8, %rsi
    cmp  $8, %rsi
    jge  .Lblk8bb

.Lblk4b:
    cmp  $4, %rsi
    jl   .Ltailb
.Lblk4bb:
    vxorpd %ymm8, %ymm8, %ymm8
    mov  %rbx, %rdx
    mov  %rdi, %rax
    sub  %rbp, %rax
    add  %r11, %rax                     # rax = &C[0][j]
    xor  %ecx, %ecx
.Lk4b:
    vbroadcastsd (%rdx), %ymm2
    vmovupd (%rax), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm8, %ymm8
    add  $8, %rdx
    add  %r9, %rax
    inc  %rcx
    cmp  %r13, %rcx
    jl   .Lk4b
    vmovupd (%rdi), %ymm3
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm8, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi)
    add  $32, %rdi
    sub  $4, %rsi

.Ltailb:                                # 1..3 columns left, scalar
    test %rsi, %rsi
    jz   .Lrowendb
.Ltailb1:
    mov  %rbx, %rdx                     # rdx = &tmp[i][0] (j2 = 0)
    mov  %rdi, %rax
    sub  %rbp, %rax
    add  %r11, %rax                     # rax = &C[0][j]
    xor  %ecx, %ecx
    vxorpd %xmm2, %xmm2, %xmm2
.Lktb:
    vmovsd (%rdx), %xmm3                # tmp[i][j2]
    vmulsd (%rax), %xmm3, %xmm3         #      * C[j2][j]
    vaddsd %xmm3, %xmm2, %xmm2
    add  $8, %rdx
    add  %r9, %rax
    inc  %rcx
    cmp  %r13, %rcx
    jl   .Lktb
    vmovsd (%rdi), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3          # beta * D[i][j]
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rdi)
    add  $8, %rdi
    dec  %rsi
    jnz  .Ltailb1
.Lrowendb:
    lea  (%rbx,%r13,8), %rbx            # next tmp row
    lea  (%rbp,%r15,8), %rbp            # next D row
    dec  %r8
    jnz  .Li2

    pop  %r8
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
.size mm2, .-mm2
.section .note.GNU-stack,"",@progbits
