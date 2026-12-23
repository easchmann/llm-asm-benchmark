# mm2 --- D = alpha*A*B*C + beta*D, with tmp (ni x nj) as scratch.
# GNU assembler, AT&T syntax, x86-64 System V. AVX/AVX2 (256-bit) only,
# no AVX-512, no FMA.

# Phase 1: tmp(i,j) = alpha * sum_k A(i,k)*B(k,j)      (j vectorized, k scalar reduction)
# Phase 2: D(i,l)   = beta*D(i,l) + sum_j tmp(i,j)*C(j,l) (l vectorized, j scalar reduction)

# Entry state (System V):
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A, 16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D

    .text
    .globl mm2
    .type  mm2, @function
mm2:
    push  %rbp
    mov   %rsp, %rbp
    push  %rbx
    push  %r12
    push  %r13
    push  %r14
    push  %r15
    sub   $32, %rsp                    # local slots

# ---- persistent register assignment ----
    mov   %rsi, %r15                   # r15 = nj (used in both phases)
    mov   %rdi, -48(%rbp)              # save ni
    mov   %rcx, -56(%rbp)              # save nl
    mov   %r8,  -64(%rbp)              # save tmp base
    mov   16(%rbp), %r12               # r12 = B base
    mov   24(%rbp), %r13               # r13 = C base
    mov   32(%rbp), %r14               # r14 = D base
    mov   %r9,  %r10                   # r10 = A row pointer (walks rows)
    mov   %rdx, %rbx                   # rbx = nk (phase 1)
    # r8   = tmp row pointer (walks rows in phase 1)

    # Broadcast scalars into all lanes so vmulpd scales every lane.
    # (Fix: previously only lane 0 of ymm0/ymm1 held alpha/beta, so lanes
    #  1-3 of vector results were multiplied by garbage/zero.)
    vbroadcastsd %xmm0, %ymm0          # ymm0 = alpha in all 4 lanes
    vbroadcastsd %xmm1, %ymm1          # ymm1 = beta in all 4 lanes

# ================= PHASE 1: tmp = alpha * A * B =================
    mov   %r15, %r11
    and   $-4, %r11                    # r11 = jvec = nj & ~3

.p1row:
    xor   %edx, %edx                   # rdx = j element index

.p1vchk:
    cmp   %r11, %rdx                   # while j < jvec
    jae   .p1sk_start
.p1vbody:
    mov   %r10, %rax                   # rax = A row base (walked by k)
    lea   (%r12,%rdx,8), %rsi          # rsi = &B(0, j)
    vxorpd %ymm4, %ymm4, %ymm4         # accumulator = 0
    mov   %rbx, %rcx                   # rcx = k = nk
.p1vk:
    vbroadcastsd (%rax), %ymm2         # A(i,k) broadcast to 4 lanes
    vmovupd (%rsi), %ymm3              # B(k, j..j+3)
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm4, %ymm4
    add   $8, %rax                     # next A element
    lea   (%rsi,%r15,8), %rsi          # next B row (advance 8*nj bytes)
    dec   %rcx
    jnz   .p1vk
    vmulpd %ymm0, %ymm4, %ymm4         # alpha * accumulator (all lanes)
    vmovupd %ymm4, (%r8,%rdx,8)        # tmp(i, j..j+3)
    add   $4, %rdx
    jmp   .p1vchk

.p1sk_start:                           # scalar remainder j: jvec..nj-1
.p1schk:
    cmp   %r15, %rdx                   # while j < nj
    jae   .p1row_end
.p1sbody:
    lea   (%r12,%rdx,8), %rsi          # rsi = &B(0, j)
    mov   %r10, %rax                   # rax = A row base
    vxorpd %xmm2, %xmm2, %xmm2         # scalar accumulator = 0
    mov   %rbx, %rcx
.p1sk:
    movsd (%rax), %xmm3                # A(i,k)
    movsd (%rsi), %xmm4                # B(k,j)
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    add   $8, %rax
    lea   (%rsi,%r15,8), %rsi
    dec   %rcx
    jnz   .p1sk
    mulsd %xmm0, %xmm2                 # low lane of ymm0 = alpha
    movsd %xmm2, (%r8,%rdx,8)          # tmp(i,j)
    inc   %rdx
    jmp   .p1schk

.p1row_end:
    lea   (%r10,%rbx,8), %r10          # A row pointer += 8*nk
    lea   (%r8,%r15,8), %r8            # tmp row pointer += 8*nj
    dec   %rdi
    jnz   .p1row

# ================= PHASE 2: D = tmp * C + beta*D =================
    mov   -48(%rbp), %rdi              # reload ni as row counter
    mov   -56(%rbp), %rbx              # rbx = nl
    mov   -64(%rbp), %r10              # r10 = tmp row pointer, back to base
    mov   %r14, %r8                    # r8 = D row pointer (walks rows)
    mov   %rbx, %r11
    and   $-4, %r11                    # r11 = lvec = nl & ~3

.p2row:
    xor   %edx, %edx                   # rdx = l element index

.p2vchk:
    cmp   %r11, %rdx                   # while l < lvec
    jae   .p2sk_start
.p2vbody:
    vmovupd (%r8,%rdx,8), %ymm5        # current D(i, l..l+3)
    vmulpd %ymm1, %ymm5, %ymm5         # beta * D (all lanes)
    lea   (%r13,%rdx,8), %rsi          # rsi = &C(0, l)
    mov   %r10, %rax                   # rax = tmp row base
    mov   %r15, %rcx                   # rcx = j = nj
.p2vj:
    vbroadcastsd (%rax), %ymm2         # tmp(i,j)
    vmovupd (%rsi), %ymm3              # C(j, l..l+3)
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm5, %ymm5
    add   $8, %rax                     # next tmp element
    lea   (%rsi,%rbx,8), %rsi          # next C row (advance 8*nl bytes)
    dec   %rcx
    jnz   .p2vj
    vmovupd %ymm5, (%r8,%rdx,8)        # store D(i, l..l+3)
    add   $4, %rdx
    jmp   .p2vchk

.p2sk_start:                           # scalar remainder l: lvec..nl-1
.p2schk:
    cmp   %rbx, %rdx                   # while l < nl
    jae   .p2row_end
.p2sbody:
    movsd (%r8,%rdx,8), %xmm2          # D(i,l)
    mulsd %xmm1, %xmm2                 # beta * D (low lane = beta)
    lea   (%r13,%rdx,8), %rsi          # rsi = &C(0, l)
    mov   %r10, %rax                   # rax = tmp row base
    mov   %r15, %rcx
.p2sj:
    movsd (%rax), %xmm3                # tmp(i,j)
    movsd (%rsi), %xmm4                # C(j,l)
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    add   $8, %rax
    lea   (%rsi,%rbx,8), %rsi
    dec   %rcx
    jnz   .p2sj
    movsd %xmm2, (%r8,%rdx,8)          # store D(i,l)
    inc   %rdx
    jmp   .p2schk

.p2row_end:
    lea   (%r8,%rbx,8), %r8            # D row pointer += 8*nl
    lea   (%r10,%r15,8), %r10          # tmp row pointer += 8*nj
    dec   %rdi
    jnz   .p2row

# ---- epilogue ----
    vzeroupper
    add   $32, %rsp
    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbx
    pop   %rbp
    ret
    .size mm2, .-mm2
