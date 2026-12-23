# mm2 - 2MM kernel
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
# Uses plain AVX (256-bit), no FMA, no AVX-512.
#
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Phase 1: tmp[i,j] = sum_k (alpha * A[i,k]) * B[k,j]
# Phase 2: D[i,j]   = beta*D[i,j] + sum_k tmp[i,k] * C[k,j]
#
# Vector path: 4 doubles per 256-bit vector; tail of (n & 3) columns per
# row handled scalar.  Every multiply/add is done in the same order as
# the C reference, so results are bit-identical.
#
# NOTE: nl lives in rcx on entry but rcx is destroyed by the phase-1 k
# loops, so nl must be spilled to the stack before phase 1 runs.

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $48, %rsp               # scratch slots

# Stack layout (rbp frame):
#   8(%rbp)  = return address
#  16(%rbp)  = B
#  24(%rbp)  = C
#  32(%rbp)  = D
# Local slots (rsp):
#    (%rsp)  = nj
#   8(%rsp)  = nk
#  16(%rsp)  = tmp base
#  24(%rsp)  = ni
#  32(%rsp)  = nl

        mov     %rsi, (%rsp)            # nj
        mov     %rdx, 8(%rsp)           # nk
        mov     %r8, 16(%rsp)           # tmp base
        mov     %rdi, 24(%rsp)          # ni
        mov     %rcx, 32(%rsp)          # nl   (rcx gets clobbered later!)

# ------------------------- PHASE 1: tmp = alpha*A*B ---------------------
        vbroadcastsd %xmm0, %ymm3       # ymm3 = alpha broadcast (low lane = alpha)
        mov     16(%rbp), %rbx          # rbx = B base
        mov     %r9, %r12               # r12 = A row base
        mov     %r8, %r13               # r13 = current tmp row pointer
        mov     %rdi, %r10              # r10 = row counter (ni)
        mov     %rdx, %rax
        shl     $3, %rax
        mov     %rax, %r11              # r11 = nk*8 (A row byte stride)
        mov     %rsi, %rax
        shl     $3, %rax
        mov     %rax, %r9               # r9  = nj*8 (tmp/B row byte stride)
        and     $-32, %rax
        mov     %rax, %rdi              # rdi = (nj*8) & -32 : vector block end bytes

.L1row:
        xor     %esi, %esi              # rsi = column byte offset in row
.L1vec:
        cmp     %rdi, %rsi              # any full 4-column blocks left?
        jae     .L1tail
        vxorpd  %ymm0, %ymm0, %ymm0     # accumulator = 0 (tmp starts at 0)
        mov     8(%rsp), %rcx           # rcx = nk
        lea     (%rbx,%rsi), %r14       # r14 = B(k, j..j+3) block pointer
        mov     %r12, %rax              # rax = A element pointer
.L1k:
        vbroadcastsd (%rax), %ymm1      # A(i,k)
        vmulpd  %ymm3, %ymm1, %ymm1     # alpha * A(i,k)
        vmulpd  (%r14), %ymm1, %ymm2    # * B(k, j..j+3)
        vaddpd  %ymm2, %ymm0, %ymm0     # accumulate
        add     $8, %rax
        add     %r9, %r14               # next B row
        dec     %rcx
        jnz     .L1k
        vmovupd %ymm0, (%r13,%rsi)      # store tmp(i, j..j+3)
        add     $32, %rsi
        jmp     .L1vec

.L1tail:
        mov     (%rsp), %rdx            # residual column count = nj & 3
        and     $3, %rdx
        jz      .L1next
.L1tcol:
        vxorpd  %xmm5, %xmm5, %xmm5     # scalar accumulator = 0
        mov     %r12, %rax              # rax = A row base
        lea     (%rbx,%rsi), %r14       # r14 = B(k, j) pointer
        mov     8(%rsp), %rcx           # rcx = nk
.L1tk:
        vmulsd  (%rax), %xmm3, %xmm6    # alpha * A(i,k)   (low lane of ymm3 = alpha)
        vmulsd  (%r14), %xmm6, %xmm6    # * B(k,j)
        vaddsd  %xmm6, %xmm5, %xmm5
        add     $8, %rax
        add     %r9, %r14
        dec     %rcx
        jnz     .L1tk
        vmovsd  %xmm5, (%r13,%rsi)      # tmp(i,j)
        add     $8, %rsi
        dec     %rdx
        jnz     .L1tcol

.L1next:
        add     %r11, %r12              # A next row (nk*8)
        add     %r9, %r13               # tmp next row (nj*8)
        dec     %r10
        jnz     .L1row

# ------------------------- PHASE 2: D = beta*D + tmp*C ------------------
        vbroadcastsd %xmm1, %ymm4       # ymm4 = beta broadcast (low lane = beta)
        mov     32(%rsp), %rax          # nl (saved; rcx is already clobbered)
        shl     $3, %rax
        mov     %rax, %r9               # r9  = nl*8 (C/D row byte stride)
        and     $-32, %rax
        mov     %rax, %rdi              # rdi = (nl*8) & -32 : vector block end bytes
        mov     (%rsp), %rax
        shl     $3, %rax
        mov     %rax, %r11              # r11 = nj*8 (tmp row byte stride)
        mov     32(%rbp), %rbx          # rbx = current D row pointer
        mov     16(%rsp), %r12          # r12 = current tmp row base
        mov     24(%rsp), %r10          # r10 = row counter (ni)

.L2row:
        xor     %esi, %esi              # rsi = column byte offset in row
.L2vec:
        cmp     %rdi, %rsi
        jae     .L2tail
        vmovupd (%rbx,%rsi), %ymm0      # D(i, j..j+3)
        vmulpd  %ymm4, %ymm0, %ymm0     # * beta (once, before k loop, as in C)
        mov     (%rsp), %rcx            # rcx = nj
        mov     %r12, %rax              # rax = tmp(i,k) element pointer
        mov     24(%rbp), %r13          # r13 = C base, then to current block
        add     %rsi, %r13
.L2k:
        vbroadcastsd (%rax), %ymm1      # tmp(i,k)
        vmulpd  (%r13), %ymm1, %ymm2    # * C(k, j..j+3)
        vaddpd  %ymm2, %ymm0, %ymm0
        add     $8, %rax
        add     %r9, %r13               # next C row
        dec     %rcx
        jnz     .L2k
        vmovupd %ymm0, (%rbx,%rsi)      # store D(i, j..j+3)
        add     $32, %rsi
        jmp     .L2vec

.L2tail:
        mov     32(%rsp), %rdx          # residual column count = nl & 3
        and     $3, %rdx
        jz      .L2next
.L2tcol:
        vmovsd  (%rbx,%rsi), %xmm5      # D(i,j)
        vmulsd  %xmm1, %xmm5, %xmm5     # * beta
        mov     %r12, %rax
        mov     24(%rbp), %r13
        add     %rsi, %r13
        mov     (%rsp), %rcx            # rcx = nj
.L2tk:
        vmovsd  (%rax), %xmm6           # tmp(i,k)
        vmulsd  (%r13), %xmm6, %xmm6    # * C(k,j)
        vaddsd  %xmm6, %xmm5, %xmm5
        add     $8, %rax
        add     %r9, %r13
        dec     %rcx
        jnz     .L2tk
        vmovsd  %xmm5, (%rbx,%rsi)      # store D(i,j)
        add     $8, %rsi
        dec     %rdx
        jnz     .L2tcol

.L2next:
        add     %r9, %rbx               # D next row (nl*8)
        add     %r11, %r12              # tmp next row (nj*8)
        dec     %r10
        jnz     .L2row

        vzeroupper
        add     $48, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   mm2, . - mm2
