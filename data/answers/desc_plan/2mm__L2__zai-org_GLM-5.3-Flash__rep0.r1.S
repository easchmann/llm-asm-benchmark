# mm2.S — D = alpha*A*B*C + beta*D  (two-phase: tmp = alpha*A*B, then D = beta*D + tmp*C)
# GNU as, AT&T syntax, x86-64 System V. AVX/AVX2 only (no AVX-512, no FMA).
#
# Fixes vs. previous version:
#  1. beta is saved from xmm1 immediately at entry (xmm1 is clobbered by the
#     phase-1 inner loops; reading it after phase 1 produced a wrong beta).
#  2. All column loops (vector blocks and scalar tails) now have a guard test
#     at the top. Previously they were do-while loops that always executed the
#     body once, so when the vector part or the tail was empty (e.g. nj < 4,
#     or nj % 4 == 0 -> empty tail) the body ran anyway and wrote past the end
#     of a tmp/D row -> out-of-bounds writes.

    .text
    .globl mm2
    .type  mm2, @function
mm2:
    # args: ni=rdi nj=rsi nk=rdx nl=rcx alpha=xmm0 beta=xmm1 tmp=r8 A=r9
    #       B=[entry_rsp+8] C=[entry_rsp+16] D=[entry_rsp+24]
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $48, %rsp                  # rsp = entry_rsp - 96; stack args at rsp+104/112/120
                                    # local slots: [rsp+0]=ni [rsp+8]=jj4 [rsp+16]=ll4 [rsp+24]=tmp

    mov  %rdi, 0(%rsp)              # save ni (phase 1 and phase 2 each need an i-counter)
    mov  %r8, 24(%rsp)              # save tmp base (phase 2 restarts tmp rows at base)
    mov  %rsi, %rbx                 # rbx = nj
    mov  %rdx, %r12                 # r12 = nk
    mov  %rcx, %r13                 # r13 = nl
    mov  %r9, %r15                  # r15 = A row pointer (advances one row per i)
    mov  %r8, %rbp                  # rbp = tmp row pointer (advances one row per i)

    mov  %rbx, %rax
    and  $-4, %rax                  # jj4 = nj & ~3
    mov  %rax, 8(%rsp)

    vmovapd %xmm0, %xmm15           # xmm15 = alpha
    vbroadcastsd %xmm15, %ymm15     # ymm15 = alpha x4
    vmovapd %xmm1, %xmm14           # xmm14 = beta  (MUST be saved before xmm1 is clobbered)

# ---------------- PHASE 1: tmp = alpha * A * B ----------------
    mov  0(%rsp), %r11              # i = ni
.Lp1_i:
    mov  8(%rsp), %rax              # rax = jj4
    mov  %rbp, %rdi                 # rdi = ptr into tmp row (current block/column)
    lea  (%rdi,%rax,8), %rsi        # rsi = end of vector part of this tmp row
    cmp  %rsi, %rdi
    jae  .Lp1_tail                  # no full 4-wide blocks (jj4 == 0): skip vector part

.Lp1_v:                             # 4-wide block: tmp[i][j..j+3] over k = 0..nk-1
    vxorpd %ymm0, %ymm0, %ymm0      # accumulator = 0
    mov  104(%rsp), %r8             # r8 = B base
    add  %rdi, %r8
    sub  %rbp, %r8                  # r8 = B + (block offset in row) = &B[k][j]
    mov  %r15, %r10                 # r10 = A row pointer (current row)
    mov  %r12, %r9                  # r9 = k = nk
.Lp1_k:
    movsd (%r10), %xmm1             # A[i][k]
    vbroadcastsd %xmm1, %ymm1
    vmovupd (%r8), %ymm2            # B[k][j..j+3]
    vmulpd %ymm2, %ymm1, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add  $8, %r10
    lea  (%r8,%rbx,8), %r8          # next B row: += nj*8
    dec  %r9
    jnz  .Lp1_k
    vmulpd %ymm15, %ymm0, %ymm0     # * alpha (once per accumulator)
    vmovupd %ymm0, (%rdi)
    add  $32, %rdi
    cmp  %rsi, %rdi
    jb   .Lp1_v

.Lp1_tail:
    lea  (%rbp,%rbx,8), %rsi        # rsi = end of this tmp row (scalar tail bound)
    cmp  %rsi, %rdi
    jae  .Lp1_row_end               # no tail columns (nj % 4 == 0): skip scalar tail
.Lp1_t:                             # scalar tail columns tmp[i][jj], jj = jj4..nj-1
    vxorpd %xmm0, %xmm0, %xmm0
    mov  104(%rsp), %r8             # r8 = B base
    add  %rdi, %r8
    sub  %rbp, %r8                  # r8 = &B[k][jj]
    mov  %r15, %r10
    mov  %r12, %r9
.Lp1_tk:
    movsd (%r10), %xmm1             # A[i][k]
    mulsd (%r8), %xmm1              # * B[k][jj]
    addsd %xmm1, %xmm0
    add  $8, %r10
    lea  (%r8,%rbx,8), %r8
    dec  %r9
    jnz  .Lp1_tk
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%rdi)
    add  $8, %rdi
    cmp  %rsi, %rdi
    jb   .Lp1_t

.Lp1_row_end:
    lea  (%r15,%r12,8), %r15        # A row += nk*8
    lea  (%rbp,%rbx,8), %rbp        # tmp row += nj*8
    dec  %r11
    jnz  .Lp1_i

# ---------------- PHASE 2: D = beta*D + tmp*C ----------------
    vbroadcastsd %xmm14, %ymm14     # ymm14 = beta x4 (xmm14 was saved at entry)
    mov  %r13, %rax
    and  $-4, %rax                  # ll4 = nl & ~3
    mov  %rax, 16(%rsp)
    mov  0(%rsp), %r11              # i = ni (re-initialized)
    mov  120(%rsp), %r15            # r15 = D row pointer (advances one row per i)
    mov  24(%rsp), %rbp             # rbp = tmp row pointer (advances one row per i)
.Lp2_i:
    mov  16(%rsp), %rax             # rax = ll4
    mov  %r15, %rdi                 # rdi = ptr into D row (current block/column)
    lea  (%rdi,%rax,8), %rsi        # rsi = end of vector part of this D row
    cmp  %rsi, %rdi
    jae  .Lp2_tail                  # no full 4-wide blocks (ll4 == 0): skip vector part

.Lp2_v:                             # 4-wide block: D[i][l..l+3] over j = 0..nj-1
    vmovupd (%rdi), %ymm0
    vmulpd %ymm14, %ymm0, %ymm0     # accumulator = beta * D[i][l..l+3]
    mov  112(%rsp), %r8             # r8 = C base
    add  %rdi, %r8
    sub  %r15, %r8                  # r8 = C + (block offset in row) = &C[j][l]
    mov  %rbp, %r10                 # r10 = tmp row pointer (current row)
    mov  %rbx, %r9                  # r9 = j = nj
.Lp2_j:
    movsd (%r10), %xmm1             # tmp[i][j]
    vbroadcastsd %xmm1, %ymm1
    vmovupd (%r8), %ymm2            # C[j][l..l+3]
    vmulpd %ymm2, %ymm1, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add  $8, %r10
    lea  (%r8,%r13,8), %r8          # next C row: += nl*8
    dec  %r9
    jnz  .Lp2_j
    vmovupd %ymm0, (%rdi)
    add  $32, %rdi
    cmp  %rsi, %rdi
    jb   .Lp2_v

.Lp2_tail:
    lea  (%r15,%r13,8), %rsi        # rsi = end of this D row (scalar tail bound)
    cmp  %rsi, %rdi
    jae  .Lp2_row_end               # no tail columns (nl % 4 == 0): skip scalar tail
.Lp2_t:                             # scalar tail columns D[i][l], l = ll4..nl-1
    movsd (%rdi), %xmm0
    mulsd %xmm14, %xmm0             # acc = beta * D[i][l]
    mov  112(%rsp), %r8
    add  %rdi, %r8
    sub  %r15, %r8                  # r8 = &C[j][l]
    mov  %rbp, %r10
    mov  %rbx, %r9
.Lp2_tj:
    movsd (%r10), %xmm1             # tmp[i][j]
    mulsd (%r8), %xmm1              # * C[j][l]
    addsd %xmm1, %xmm0
    add  $8, %r10
    lea  (%r8,%r13,8), %r8
    dec  %r9
    jnz  .Lp2_tj
    movsd %xmm0, (%rdi)
    add  $8, %rdi
    cmp  %rsi, %rdi
    jb   .Lp2_t

.Lp2_row_end:
    lea  (%r15,%r13,8), %r15        # D row += nl*8
    lea  (%rbp,%rbx,8), %rbp        # tmp row += nj*8
    dec  %r11
    jnz  .Lp2_i

    add  $48, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size mm2, .-mm2
