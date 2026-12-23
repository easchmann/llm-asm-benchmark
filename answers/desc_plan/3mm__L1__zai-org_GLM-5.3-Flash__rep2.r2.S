# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Phase 1: E (ni x nj) = A (ni x nk) * B (nk x nj)   -- contraction over nk
# Phase 2: F (nj x nl) = C (nj x nm) * D (nm x nl)   -- contraction over nm
# Phase 3: G (ni x nl) = E (ni x nj) * F (nj x nl)   -- contraction over nj
#
# System V x86-64 arg layout:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
#   stack args (relative to rbp after "push %rbp"):
#     16(%rbp) = A, 24(%rbp) = B, 32(%rbp) = F,
#     40(%rbp) = C, 48(%rbp) = D, 56(%rbp) = G
#
# Frame layout (rsp after "sub $48" = rbp-88; spill area lies strictly below
# the pushed callee-saved registers, so nothing is clobbered):
#     -48(%rbp) = E base   -56(%rbp) = nm   -64(%rbp) = nl
#     -72(%rbp) = nj      -80(%rbp) = ni
#
# Kernel (identical for all three phases): outer loop over output rows, then
# 4-double (32-byte) chunks of the output row accumulated with
# broadcast + vmulpd + vaddpd, then a scalar SSE tail for width & 3 columns.
# IMPORTANT: the chunk count (width>>2) and tail count (width&3) are
# re-derived from the width register r14 at the top of EVERY row, since they
# are consumed by countdown loops within each row.

    .text
    .globl mm3
    .p2align 4

mm3:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $48, %rsp                 # spill area, strictly below the pushed regs

    mov %r9,  -48(%rbp)            # E base pointer (phase 3 needs it)
    mov %r8,  -56(%rbp)            # nm
    mov %rcx, -64(%rbp)            # nl
    mov %rsi, -72(%rbp)            # nj
    mov %rdi, -80(%rbp)            # ni

/* ================= Phase 1: E = A * B ================= */
    mov %rdx, %rbx                 # contraction count = nk
    mov %rdx, %r13
    shl $3, %r13                   # astride = 8*nk (A row stride)
    mov -72(%rbp), %r12
    shl $3, %r12                   # estride = 8*nj (E row stride = B row stride)
    mov -72(%rbp), %r14            # width = nj
    mov 16(%rbp), %rcx             # A row pointer
    mov 24(%rbp), %r15             # B base
    mov -48(%rbp), %r8             # E row pointer
    mov -80(%rbp), %rdi            # row loop count = ni

.Lp1row:
    mov %r14, %r10
    shr $2, %r10                   # vector chunk count = nj >> 2 (per row!)
    mov %r14, %rsi
    and $3, %rsi                   # scalar tail count = nj & 3 (per row!)
    xor %eax, %eax                 # rax = byte offset within output row
    test %r10, %r10
    jz .Lp1tail
.Lp1vec:
    vxorpd %ymm1, %ymm1, %ymm1     # accumulator = 0
    mov %rbx, %rdx                 # k counter = nk
    mov %rcx, %r9                  # &A[i][0]
    lea (%r15,%rax,1), %r11        # &B[0][jc]
.Lp1k:
    vbroadcastsd (%r9), %ymm0      # broadcast A[i][k]
    vmovupd (%r11), %ymm2          # B[k][jc..jc+3]
    vmulpd %ymm2, %ymm0, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1
    add $8, %r9                    # next scalar
    add %r12, %r11                 # next B row (+8*nj)
    dec %rdx
    jnz .Lp1k
    vmovupd %ymm1, (%r8,%rax,1)    # store 4 doubles of E row
    add $32, %rax
    dec %r10
    jnz .Lp1vec
.Lp1tail:
    test %rsi, %rsi
    jz .Lp1rowend
    mov %r14, %rax                 # restart offset: (nj & ~3) * 8
    and $-4, %rax
    shl $3, %rax
.Lp1sc:
    vxorpd %xmm1, %xmm1, %xmm1     # accumulator = 0
    mov %rbx, %rdx
    mov %rcx, %r9
    lea (%r15,%rax,1), %r11
.Lp1sk:
    vmovsd (%r9), %xmm0
    vmulsd (%r11), %xmm0, %xmm0
    vaddsd %xmm0, %xmm1, %xmm1
    add $8, %r9
    add %r12, %r11
    dec %rdx
    jnz .Lp1sk
    vmovsd %xmm1, (%r8,%rax,1)     # store one double of E row
    add $8, %rax
    dec %rsi
    jnz .Lp1sc
.Lp1rowend:
    add %r13, %rcx                 # Arow += 8*nk
    add %r12, %r8                  # Erow += 8*nj
    dec %rdi
    jnz .Lp1row

/* ================= Phase 2: F = C * D ================= */
    mov -56(%rbp), %rbx            # contraction count = nm
    mov %rbx, %r13
    shl $3, %r13                   # cstride = 8*nm (C row stride)
    mov -64(%rbp), %r12
    shl $3, %r12                   # dstride = 8*nl (D row stride = F row stride)
    mov -64(%rbp), %r14            # width = nl
    mov 40(%rbp), %rcx             # C row pointer
    mov 48(%rbp), %r15             # D base
    mov 32(%rbp), %r8              # F row pointer
    mov -72(%rbp), %rdi            # row loop count = nj

.Lp2row:
    mov %r14, %r10
    shr $2, %r10                   # chunk count = nl >> 2 (per row!)
    mov %r14, %rsi
    and $3, %rsi                   # tail count = nl & 3 (per row!)
    xor %eax, %eax
    test %r10, %r10
    jz .Lp2tail
.Lp2vec:
    vxorpd %ymm1, %ymm1, %ymm1
    mov %rbx, %rdx                 # k counter = nm
    mov %rcx, %r9                  # &C[i][0]
    lea (%r15,%rax,1), %r11        # &D[0][jc]
.Lp2k:
    vbroadcastsd (%r9), %ymm0
    vmovupd (%r11), %ymm2
    vmulpd %ymm2, %ymm0, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1
    add $8, %r9
    add %r12, %r11                 # next D row (+8*nl)
    dec %rdx
    jnz .Lp2k
    vmovupd %ymm1, (%r8,%rax,1)
    add $32, %rax
    dec %r10
    jnz .Lp2vec
.Lp2tail:
    test %rsi, %rsi
    jz .Lp2rowend
    mov %r14, %rax                 # restart offset: (nl & ~3) * 8
    and $-4, %rax
    shl $3, %rax
.Lp2sc:
    vxorpd %xmm1, %xmm1, %xmm1
    mov %rbx, %rdx
    mov %rcx, %r9
    lea (%r15,%rax,1), %r11
.Lp2sk:
    vmovsd (%r9), %xmm0
    vmulsd (%r11), %xmm0, %xmm0
    vaddsd %xmm0, %xmm1, %xmm1
    add $8, %r9
    add %r12, %r11
    dec %rdx
    jnz .Lp2sk
    vmovsd %xmm1, (%r8,%rax,1)
    add $8, %rax
    dec %rsi
    jnz .Lp2sc
.Lp2rowend:
    add %r13, %rcx                 # Crow += 8*nm
    add %r12, %r8                  # Frow += 8*nl
    dec %rdi
    jnz .Lp2row

/* ================= Phase 3: G = E * F ================= */
    mov -72(%rbp), %rbx            # contraction count = nj
    mov %rbx, %r13
    shl $3, %r13                   # estride = 8*nj (E row stride)
    mov -64(%rbp), %r12
    shl $3, %r12                   # fstride = 8*nl (F/G row stride)
    mov -64(%rbp), %r14            # width = nl
    mov -48(%rbp), %rcx            # E row pointer
    mov 32(%rbp), %r15             # F base
    mov 56(%rbp), %r8              # G row pointer
    mov -80(%rbp), %rdi            # row loop count = ni

.Lp3row:
    mov %r14, %r10
    shr $2, %r10                   # chunk count = nl >> 2 (per row!)
    mov %r14, %rsi
    and $3, %rsi                   # tail count = nl & 3 (per row!)
    xor %eax, %eax
    test %r10, %r10
    jz .Lp3tail
.Lp3vec:
    vxorpd %ymm1, %ymm1, %ymm1
    mov %rbx, %rdx                 # k counter = nj
    mov %rcx, %r9                  # &E[i][0]
    lea (%r15,%rax,1), %r11        # &F[0][jc]
.Lp3k:
    vbroadcastsd (%r9), %ymm0
    vmovupd (%r11), %ymm2
    vmulpd %ymm2, %ymm0, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1
    add $8, %r9
    add %r12, %r11                 # next F row (+8*nl)
    dec %rdx
    jnz .Lp3k
    vmovupd %ymm1, (%r8,%rax,1)
    add $32, %rax
    dec %r10
    jnz .Lp3vec
.Lp3tail:
    test %rsi, %rsi
    jz .Lp3rowend
    mov %r14, %rax                 # restart offset: (nl & ~3) * 8
    and $-4, %rax
    shl $3, %rax
.Lp3sc:
    vxorpd %xmm1, %xmm1, %xmm1
    mov %rbx, %rdx
    mov %rcx, %r9
    lea (%r15,%rax,1), %r11
.Lp3sk:
    vmovsd (%r9), %xmm0
    vmulsd (%r11), %xmm0, %xmm0
    vaddsd %xmm0, %xmm1, %xmm1
    add $8, %r9
    add %r12, %r11
    dec %rdx
    jnz .Lp3sk
    vmovsd %xmm1, (%r8,%rax,1)
    add $8, %rax
    dec %rsi
    jnz .Lp3sc
.Lp3rowend:
    add %r13, %rcx                 # Erow += 8*nj
    add %r12, %r8                  # Grow += 8*nl
    dec %rdi
    jnz .Lp3row

    vzeroupper
    add $48, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size mm3, . - mm3
