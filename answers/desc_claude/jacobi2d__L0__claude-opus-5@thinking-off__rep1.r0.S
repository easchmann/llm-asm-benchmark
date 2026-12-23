    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

# ============================================================
# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
# ============================================================

# Macro: one full sweep  dst[i][j] = 0.2*(src[i][j] + src[i][j-1]
#                                   + src[i][j+1] + src[i+1][j] + src[i-1][j])
# %1 = register holding src base, %2 = register holding dst base
# Clobbers: r8, r9, r10, r11, rax
# Uses: rbx = n*8 (row stride in bytes), r12 = (n-2) count,
#       r13 = vector trip count*8, r14 = scalar tail start offset
.macro SWEEP src, dst
        movq    %rsi, %rax
        subq    $1, %rax                # n-1  (row limit, exclusive)
        movq    $1, %r8                 # i = 1
        cmpq    %r8, %rax
        jle     9f                      # n-2 <= 0 : nothing (n>=3 so won't happen)
1:                                      # ---- row loop ----
        # r9  = &src[i*n]
        movq    %r8, %r9
        imulq   %rbx, %r9               # i*n*8
        leaq    (\src,%r9), %r10        # src row i
        leaq    (\dst,%r9), %r11        # dst row i

        # pointers: center = r10+8 (j=1), left = r10, right = r10+16
        #           up = r10-rbx+8, down = r10+rbx+8
        xorq    %rax, %rax              # byte offset within row, from j=1
        cmpq    $0, %r13
        je      3f
2:                                      # ---- vector loop, 4 doubles ----
        vmovupd 8(%r10,%rax), %ymm0     # center
        vaddpd  0(%r10,%rax), %ymm0, %ymm0   # left
        vmovupd 16(%r10,%rax), %ymm1    # right
        vaddpd  %ymm1, %ymm0, %ymm0
        movq    %r10, %r9
        subq    %rbx, %r9
        vmovupd 8(%r9,%rax), %ymm1      # up   (row i-1)
        vaddpd  %ymm1, %ymm0, %ymm0
        movq    %r10, %r9
        addq    %rbx, %r9
        vmovupd 8(%r9,%rax), %ymm1      # down (row i+1)
        vaddpd  %ymm1, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0    # * 0.2
        vmovupd %ymm0, 8(%r11,%rax)
        addq    $32, %rax
        cmpq    %r13, %rax
        jb      2b
3:                                      # ---- scalar tail ----
        cmpq    %r14, %rax
        jae     8f
4:
        vmovsd  8(%r10,%rax), %xmm0
        vaddsd  0(%r10,%rax), %xmm0, %xmm0
        vaddsd  16(%r10,%rax), %xmm0, %xmm0
        movq    %r10, %r9
        subq    %rbx, %r9
        vaddsd  8(%r9,%rax), %xmm0, %xmm0
        movq    %r10, %r9
        addq    %rbx, %r9
        vaddsd  8(%r9,%rax), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, 8(%r11,%rax)
        addq    $8, %rax
        cmpq    %r14, %rax
        jb      4b
8:
        addq    $1, %r8
        movq    %rsi, %rax
        subq    $1, %rax
        cmpq    %rax, %r8
        jl      1b
9:
.endm

jacobi2d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdi, %rdi
        jle     .Ldone

        movq    %rdx, %r15              # A
        movq    %rcx, %rbp              # B

        # row stride in bytes
        movq    %rsi, %rbx
        shlq    $3, %rbx                # n*8

        # interior count m = n-2  (n >= 3 so m >= 1)
        movq    %rsi, %r12
        subq    $2, %r12

        # vector trip bytes = (m & ~3) * 8 ; tail end bytes = m*8
        movq    %r12, %r13
        andq    $-4, %r13
        shlq    $3, %r13
        movq    %r12, %r14
        shlq    $3, %r14

        # broadcast 0.2
        vmovsd  .Lpoint2(%rip), %xmm15
        vbroadcastsd .Lpoint2(%rip), %ymm15

        movq    %rdi, %rcx              # t counter
.Ltloop:
        SWEEP   %r15, %rbp              # B <- f(A)
        SWEEP   %rbp, %r15              # A <- f(B)
        subq    $1, %rcx
        jnz     .Ltloop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align  8
.Lpoint2:
        .quad   0x3FC999999999999A      # 0.2
