# ===========================================================================
#  heat3d.S  --  x86-64 Linux, System V AMD64 ABI, GNU assembler, AT&T syntax
#
#     void heat3d(long tsteps, long n, double *A, double *B);
#
#     Arguments:  rdi = tsteps,  rsi = n,  rdx = A,  rcx = B
#
#     Memory layout: element (i,j,k) of an n x n x n array lives at linear
#     index ((i)*n + (j))*n + (k), i.e. at byte offset
#         i*(n*n*8) + j*(n*8) + k*8
#     so k is the contiguous dimension.
#
#     Register map:
#         rdi  = tsteps countdown
#         rsi  = n
#         rdx  = base of A          (never modified)
#         rcx  = base of B          (never modified)
#         r8   = n*8      = row   stride
#         r9   = n*n*8    = plane stride
#         r10  = -r9
#         r11  = -r8
#         ymm15 / xmm14 = 0.125
#     Scratch used inside the SWEEP macro:
#         r12, r13 = current source / destination plane bases
#         rax, rbx = current source / destination element pointers
#         r14 = i counter, r15 = j counter, rbp = remaining k counter
#
#     Only SSE2 / AVX / AVX2 instructions are used.  No calls are made.
#
#     Every k row is processed with 4-wide AVX2 vectors plus a scalar tail
#     of 0..3 elements, computing exactly the same arithmetic as the C code:
#         t1 = 0.125 * ((a(i+1) - 2.0*c) + a(i-1))
#         t2 = 0.125 * ((a(j+1) - 2.0*c) + a(j-1))
#         t3 = 0.125 * ((a(k+1) - 2.0*c) + a(k-1))
#         dst = ((t1 + t2) + t3) + c          with c = a(i,j,k)
# ===========================================================================

# ---------------------------------------------------------------------------
#   SWEEP sreg, dreg :  compute dst(i,j,k) = stencil(src) for 1<=i,j,k<=n-2
#
#   \sreg = source array base,  \dreg = destination array base.
#   Expects rsi, r8, r9, r10, r11, ymm15, xmm14 as described above.
# ---------------------------------------------------------------------------
        .macro  SWEEP sreg, dreg
        movq    \sreg, %r12              # source array base
        movq    \dreg, %r13              # destination array base
        addq    %r9, %r12                # first processed plane is i = 1
        addq    %r9, %r13
        leaq    -2(%rsi), %r14           # i runs n-2 times

1:      leaq    8(%r12,%r8), %rax        # rax = &src(i,1,1)
        leaq    8(%r13,%r8), %rbx        # rbx = &dst(i,1,1)
        leaq    -2(%rsi), %r15           # j runs n-2 times

2:      movq    %rsi, %rbp
        subq    $2, %rbp                 # rbp = number of k's = n-2
        cmpq    $4, %rbp
        jb      6f

3:      # ---------------- 4 k's at a time ----------------
        vmovupd (%rax),          %ymm0   # c        = src(i,j,k..k+3)
        vmovupd 8(%rax),         %ymm1   #          = src(i,j,k+1)
        vmovupd -8(%rax),        %ymm2   #          = src(i,j,k-1)
        vmovupd (%rax,%r9),      %ymm3   #          = src(i+1,j,k)
        vmovupd (%rax,%r10),     %ymm4   #          = src(i-1,j,k)
        vmovupd (%rax,%r8),      %ymm5   #          = src(i,j+1,k)
        vmovupd (%rax,%r11),     %ymm6   #          = src(i,j-1,k)

        vaddpd  %ymm0, %ymm0, %ymm7      # 2 * c

        vsubpd  %ymm7, %ymm3, %ymm3      # a(i+1) - 2c
        vaddpd  %ymm4, %ymm3, %ymm3      #        + a(i-1)
        vmulpd  %ymm15, %ymm3, %ymm3     # t1

        vsubpd  %ymm7, %ymm5, %ymm5      # a(j+1) - 2c
        vaddpd  %ymm6, %ymm5, %ymm5      #        + a(j-1)
        vmulpd  %ymm15, %ymm5, %ymm5     # t2

        vsubpd  %ymm7, %ymm1, %ymm1      # a(k+1) - 2c
        vaddpd  %ymm2, %ymm1, %ymm1      #        + a(k-1)
        vmulpd  %ymm15, %ymm1, %ymm1     # t3

        vaddpd  %ymm5, %ymm3, %ymm3      # t1 + t2
        vaddpd  %ymm1, %ymm3, %ymm3      #  + t3
        vaddpd  %ymm0, %ymm3, %ymm3      #  + c
        vmovupd %ymm3, (%rbx)            # store dst(i,j,k..k+3)

        addq    $32, %rax
        addq    $32, %rbx
        subq    $4, %rbp
        cmpq    $4, %rbp
        jae     3b

6:      # ---------------- scalar tail, 0..3 k's ----------------
        testq   %rbp, %rbp
        jz      5f

4:      vmovsd  (%rax),          %xmm0   # c
        vmovsd  8(%rax),         %xmm1   # k+1
        vmovsd  -8(%rax),        %xmm2   # k-1
        vmovsd  (%rax,%r9),      %xmm3   # i+1
        vmovsd  (%rax,%r10),     %xmm4   # i-1
        vmovsd  (%rax,%r8),      %xmm5   # j+1
        vmovsd  (%rax,%r11),     %xmm6   # j-1

        vaddsd  %xmm0, %xmm0, %xmm7      # 2 * c

        vsubsd  %xmm7, %xmm3, %xmm3
        vaddsd  %xmm4, %xmm3, %xmm3
        vmulsd  %xmm14, %xmm3, %xmm3     # t1

        vsubsd  %xmm7, %xmm5, %xmm5
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm14, %xmm5, %xmm5     # t2

        vsubsd  %xmm7, %xmm1, %xmm1
        vaddsd  %xmm2, %xmm1, %xmm1
        vmulsd  %xmm14, %xmm1, %xmm1     # t3

        vaddsd  %xmm5, %xmm3, %xmm3
        vaddsd  %xmm1, %xmm3, %xmm3
        vaddsd  %xmm0, %xmm3, %xmm3      # + c
        vmovsd  %xmm3, (%rbx)

        addq    $8, %rax
        addq    $8, %rbx
        decq    %rbp
        jnz     4b

5:      # ---------------- next row (j = j+1, k = 1) ----------------
        addq    $16, %rax
        addq    $16, %rbx
        decq    %r15
        jnz     2b

        addq    %r9, %r12                # next plane (i = i+1)
        addq    %r9, %r13
        decq    %r14
        jnz     1b
        .endm


        .text
        .p2align 4
        .globl  heat3d
        .type   heat3d,@function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        leaq    (,%rsi,8), %r8           # r8  = n*8     row stride
        imulq   %rsi, %r8, %r9           # r9  = n*n*8   plane stride
        movq    %r9, %r10
        negq    %r10                     # r10 = -plane stride
        movq    %r8, %r11
        negq    %r11                     # r11 = -row stride

        vmovupd .LC0(%rip), %ymm15
        vmovsd  .LC1(%rip), %xmm14

        .p2align 4
.Ltloop:
        SWEEP   %rdx, %rcx               # A -> B
        SWEEP   %rcx, %rdx               # B -> A
        decq    %rdi
        jnz     .Ltloop

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align  32
.LC0:
        .double 0.125, 0.125, 0.125, 0.125
        .align  8
.LC1:
        .double 0.125
