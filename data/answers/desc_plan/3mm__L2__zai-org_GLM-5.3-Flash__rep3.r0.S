# mm3: G = (A*B)*(C*D) for row-major matrices
#   A: ni x nk, B: nk x nj, C: nj x nm, D: nm x nl
#   E (ni x nj) and F (nj x nl) are scratch for the intermediate products
#   G: ni x nl (output only)
#
# GNU as, AT&T syntax, System V x86-64 Linux. AVX/AVX2, no AVX-512, no FMA.
#
# Plan: three phase-identical triple loops, vectorized over the fast (column)
# dimension in 4-double YMM chunks, with a scalar tail of (N mod 4) columns.

    .text
    .globl mm3
    .type  mm3, @function
mm3:
    # Callee-saved registers survive all three phases:
    #   r12 = ni, r13 = nj, r14 = nk, r15 = nl, rbx = nm, rbp = E base
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r12              # ni
    mov  %rsi, %r13              # nj
    mov  %rdx, %r14              # nk
    mov  %rcx, %r15              # nl
    mov  %r8,  %rbx              # nm
    mov  %r9,  %rbp              # E base
    # Stack arguments (offsets after the six pushes):
    #   A = 56(%rsp), B = 64(%rsp), F = 72(%rsp),
    #   C = 80(%rsp), D = 88(%rsp), G = 96(%rsp)

# ---------------------------------------------------------------- PHASE 1
# E = A * B : ni rows, reduction over k (0..nk-1), columns over nj.
#   rdi = current A row base (advanced by nk*8 per row)
#   rsi = B base (fixed)
#   rdx = current E row base (advanced by nj*8 per row)
#   r8  = nj*8 (row width in bytes; also B row stride: B[j][..] row k is
#               at B + k*nj*8 + j*8)
#   r9  = column byte offset within the row
#   rax = broadcast walker (A[i][k]), r11 = B walker, rcx = k countdown
#   r10 = row countdown
    mov  %r13, %r8
    shl  $3, %r8                 # r8 = nj*8
    mov  56(%rsp), %rdi          # A base = current A row base
    mov  64(%rsp), %rsi          # B base
    mov  %rbp, %rdx              # current E row base
    mov  %r12, %r10              # row countdown = ni

.Lp1_row:
    xor  %r9d, %r9d              # column byte offset = 0
.Lp1_blocks:
    lea  32(%r9), %rax
    cmp  %r8, %rax
    ja   .Lp1_tail               # block fits iff r9+32 <= width
    vpxor %ymm0, %ymm0, %ymm0    # zero 4-column accumulator
    mov  %rdi, %rax              # broadcast walker = &A[i][0]
    lea  (%rsi,%r9), %r11        # &B[0][j]
    mov  %r14, %rcx              # k countdown = nk
.Lp1_k:
    vbroadcastsd (%rax), %ymm1   # A[i][k]
    vmovupd (%r11), %ymm2        # B[k][j..j+3]
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add  $8, %rax
    add  %r8, %r11               # &B[k+1][j]
    dec  %rcx
    jnz  .Lp1_k
    vmovupd %ymm0, (%rdx,%r9)
    add  $32, %r9
    jmp  .Lp1_blocks
.Lp1_tail:
    cmp  %r9, %r8
    jbe  .Lp1_endrow             # r9 >= width -> tail finished
    vpxor %xmm0, %xmm0, %xmm0
    mov  %rdi, %rax
    lea  (%rsi,%r9), %r11
    mov  %r14, %rcx
.Lp1_kt:
    vmovsd (%rax), %xmm1         # A[i][k]
    vmulsd (%r11), %xmm1, %xmm1  # B[k][j]
    vaddsd %xmm1, %xmm0, %xmm0
    add  $8, %rax
    add  %r8, %r11
    dec  %rcx
    jnz  .Lp1_kt
    vmovsd %xmm0, (%rdx,%r9)
    add  $8, %r9
    jmp  .Lp1_blocks
.Lp1_endrow:
    dec  %r10
    jz   .Lp1_done
    mov  %r14, %rax
    shl  $3, %rax
    add  %rax, %rdi              # next A row
    add  %r8, %rdx               # next E row
    jmp  .Lp1_row
.Lp1_done:

# ---------------------------------------------------------------- PHASE 2
# F = C * D : nj rows, reduction over m (0..nm-1), columns over nl.
#   rsi = current C row base (advanced by nm*8 per row)
#   rdi = D base (fixed)
#   rdx = current F row base (advanced by nl*8 per row)
#   r8  = nl*8 (row width; also D row stride)
#   r9  = column byte offset
#   rax = broadcast walker (C[j][m]), r11 = D walker, rcx = m countdown
#   r10 = row countdown (nj)
    mov  80(%rsp), %rsi          # C base = current C row base
    mov  88(%rsp), %rdi          # D base
    mov  72(%rsp), %rdx          # current F row base
    mov  %r15, %r8
    shl  $3, %r8                 # r8 = nl*8
    mov  %r13, %r10              # row countdown = nj

.Lp2_row:
    xor  %r9d, %r9d
.Lp2_blocks:
    lea  32(%r9), %rax
    cmp  %r8, %rax
    ja   .Lp2_tail
    vpxor %ymm0, %ymm0, %ymm0
    mov  %rsi, %rax              # &C[j][0]
    lea  (%rdi,%r9), %r11        # &D[0][l]
    mov  %rbx, %rcx              # m countdown = nm
.Lp2_m:
    vbroadcastsd (%rax), %ymm1   # C[j][m]
    vmovupd (%r11), %ymm2        # D[m][l..l+3]
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add  $8, %rax
    add  %r8, %r11               # &D[m+1][l]
    dec  %rcx
    jnz  .Lp2_m
    vmovupd %ymm0, (%rdx,%r9)
    add  $32, %r9
    jmp  .Lp2_blocks
.Lp2_tail:
    cmp  %r9, %r8
    jbe  .Lp2_endrow
    vpxor %xmm0, %xmm0, %xmm0
    mov  %rsi, %rax
    lea  (%rdi,%r9), %r11
    mov  %rbx, %rcx
.Lp2_mt:
    vmovsd (%rax), %xmm1
    vmulsd (%r11), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add  $8, %rax
    add  %r8, %r11
    dec  %rcx
    jnz  .Lp2_mt
    vmovsd %xmm0, (%rdx,%r9)
    add  $8, %r9
    jmp  .Lp2_blocks
.Lp2_endrow:
    dec  %r10
    jz   .Lp2_done
    mov  %rbx, %rax
    shl  $3, %rax
    add  %rax, %rsi              # next C row
    add  %r8, %rdx               # next F row
    jmp  .Lp2_row
.Lp2_done:

# ---------------------------------------------------------------- PHASE 3
# G = E * F : ni rows, reduction over j (0..nj-1), columns over nl.
#   rbp = current E row base (advanced by nj*8 per row)
#   rsi = F base (fixed)
#   rdx = current G row base (advanced by nl*8 per row)
#   r8  = nl*8 (row width; also F row stride)
#   r9  = column byte offset
#   rax = broadcast walker (E[i][j]), r11 = F walker, rcx = j countdown
#   r10 = row countdown (ni)
    mov  72(%rsp), %rsi          # F base
    mov  96(%rsp), %rdx          # current G row base
    mov  %r15, %r8
    shl  $3, %r8                 # r8 = nl*8
    mov  %r12, %r10              # row countdown = ni

.Lp3_row:
    xor  %r9d, %r9d
.Lp3_blocks:
    lea  32(%r9), %rax
    cmp  %r8, %rax
    ja   .Lp3_tail
    vpxor %ymm0, %ymm0, %ymm0
    mov  %rbp, %rax              # &E[i][0]
    lea  (%rsi,%r9), %r11        # &F[0][l]
    mov  %r13, %rcx              # j countdown = nj
.Lp3_j:
    vbroadcastsd (%rax), %ymm1   # E[i][j]
    vmovupd (%r11), %ymm2        # F[j][l..l+3]
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add  $8, %rax
    add  %r8, %r11               # &F[j+1][l]
    dec  %rcx
    jnz  .Lp3_j
    vmovupd %ymm0, (%rdx,%r9)
    add  $32, %r9
    jmp  .Lp3_blocks
.Lp3_tail:
    cmp  %r9, %r8
    jbe  .Lp3_endrow
    vpxor %xmm0, %xmm0, %xmm0
    mov  %rbp, %rax
    lea  (%rsi,%r9), %r11
    mov  %r13, %rcx
.Lp3_jt:
    vmovsd (%rax), %xmm1
    vmulsd (%r11), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add  $8, %rax
    add  %r8, %r11
    dec  %rcx
    jnz  .Lp3_jt
    vmovsd %xmm0, (%rdx,%r9)
    add  $8, %r9
    jmp  .Lp3_blocks
.Lp3_endrow:
    dec  %r10
    jz   .Lp3_done
    mov  %r13, %rax
    shl  $3, %rax
    add  %rax, %rbp              # next E row
    add  %r8, %rdx               # next G row
    jmp  .Lp3_row
.Lp3_done:

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size mm3, .-mm3
