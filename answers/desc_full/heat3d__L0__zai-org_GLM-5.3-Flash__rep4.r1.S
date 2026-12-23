# -----------------------------------------------------------------------------
# heat3d(tsteps, n, A, B)
#
# 7-point 3D heat stencil, interior elements only, boundaries untouched.
# Two half-steps per time step: A -> B, then B -> A (pointers swapped,
# so the stencil body exists once).
#
# Element (i,j,k) is at ((i*n + j)*n + k).  The k axis is contiguous and
# is vectorized 4 doubles at a time (AVX, vmovupd/vaddpd/vmulpd), with a
# scalar remainder of 0..3 elements.
#
# NOTE on the constants: VEX VMOVDDUP with a ymm destination is a full
# 256-bit interleaved load (m256), NOT an m64 broadcast - it would read
# past the constants and put garbage in lanes 2-3.  vbroadcastsd (AVX2)
# is the proper m64 -> all-lanes broadcast and is used here.
#
# Computation per output element reproduces the exact C expression and
# its rounding order:
#   t_i = 0.125*((A(i+1) - 2.0*A) + A(i-1))
#   t_j = 0.125*((A(j+1) - 2.0*A) + A(j-1))
#   t_k = 0.125*((A(k+1) - 2.0*A) + A(k-1))
#   dst = ((t_i + t_j) + t_k) + A
# (here "- 2.0*A" is computed as "A + (-2.0*A)" via vmulpd with a -2.0
#  broadcast; both are bit-exact equivalent under round-to-nearest-even,
#  since multiplying by a power of two and negating are both exact)
# -----------------------------------------------------------------------------
        .text
        .globl  heat3d
        .type   heat3d, @function
        .p2align 4
heat3d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp

        # ---- register map -------------------------------------------------
        # rbx  : n-2 (number of interior elements per dimension)
        # r9   : 8*n   (row / j+1 stride, bytes)
        # rbp  : -8*n
        # r10  : 8*n*n (i+1 plane stride, bytes)
        # r15  : -8*n*n
        # r11  : half-step counter (2*tsteps)
        # r12  : i index (1 .. n-2)
        # r8   : j index (1 .. n-2)
        # r13  : current source base pointer
        # r14  : current destination base pointer
        # rsi/rdi : current source/destination row base (k = 0)
        # rax/rdx : running k pointers (source / destination)
        # rcx  : k-loop trip counter
        # ymm0 : broadcast -2.0        ymm1 : broadcast 0.125

        movq    %rsi, %rbx              # n
        movq    %rbx, %r9
        shlq    $3, %r9                 # r9 = 8n
        movq    %r9, %rbp
        negq    %rbp                    # rbp = -8n
        movq    %rbx, %rax
        imulq   %r9, %rax               # 8*n*n
        movq    %rax, %r10              # r10 = 8n^2
        movq    %rax, %r15
        negq    %r15                    # r15 = -8n^2
        addq    $-2, %rbx               # rbx = n - 2

        leaq    (%rdi,%rdi), %r11       # 2 * tsteps
        movq    %rdx, %r13              # source = A
        movq    %rcx, %r14              # destination = B

        vbroadcastsd .LCm2(%rip), %ymm0     # all lanes = -2.0
        vbroadcastsd .LC125(%rip), %ymm1    # all lanes = 0.125

.Ltime:
        movq    $1, %r12                # i = 1
.Li_loop:
        movq    %r10, %rax
        imulq   %r12, %rax              # i * 8n^2
        movq    %r13, %rsi
        addq    %rax, %rsi
        addq    %r9, %rsi               # rsi = &src[i][1][0]
        movq    %r14, %rdi
        addq    %rax, %rdi
        addq    %r9, %rdi               # rdi = &dst[i][1][0]
        movq    $1, %r8                 # j = 1
.Lj_loop:
        movq    %rsi, %rax
        addq    $8, %rax                # rax = &src[i][j][1]   (k = 1)
        movq    %rdi, %rdx
        addq    $8, %rdx                # rdx = &dst[i][j][1]   (k = 1)

        movq    %rbx, %rcx
        shrq    $2, %rcx                # number of full 4-wide blocks
        jz      .Lktail

        .p2align 4
.kvec:
        vmovupd (%rax), %ymm2            # A(i,j,k..k+3)
        vmulpd  %ymm0, %ymm2, %ymm4      # -2.0*A
        vaddpd  (%rax,%r10), %ymm4, %ymm3    # A(i+1) - 2A
        vaddpd  (%rax,%r15), %ymm3, %ymm3    # + A(i-1)
        vmulpd  %ymm1, %ymm3, %ymm3          # t_i = 0.125 * (...)

        vaddpd  (%rax,%r9), %ymm4, %ymm5     # A(j+1) - 2A
        vaddpd  (%rax,%rbp), %ymm5, %ymm5    # + A(j-1)
        vmulpd  %ymm1, %ymm5, %ymm5          # t_j

        vaddpd  %ymm5, %ymm3, %ymm3          # t_i + t_j

        vaddpd  8(%rax), %ymm4, %ymm5        # A(k+1) - 2A
        vaddpd  -8(%rax), %ymm5, %ymm5       # + A(k-1)
        vmulpd  %ymm1, %ymm5, %ymm5          # t_k
        vaddpd  %ymm5, %ymm3, %ymm3          # (t_i + t_j) + t_k

        vaddpd  %ymm2, %ymm3, %ymm3          # + A(i,j,k)
        vmovupd %ymm3, (%rdx)

        addq    $32, %rax
        addq    $32, %rdx
        decq    %rcx
        jne     .kvec

.Lktail:
        movq    %rbx, %rcx
        andq    $3, %rcx                # 0..3 remaining elements
        jz      .Lknext
.kscal:
        vmovsd  (%rax), %xmm2            # A(i,j,k)
        vmulsd  %xmm0, %xmm2, %xmm4      # -2.0*A
        vaddsd  (%rax,%r10), %xmm4, %xmm3   # A(i+1) - 2A
        vaddsd  (%rax,%r15), %xmm3, %xmm3   # + A(i-1)
        vmulsd  %xmm1, %xmm3, %xmm3         # t_i
        vaddsd  (%rax,%r9), %xmm4, %xmm5    # A(j+1) - 2A
        vaddsd  (%rax,%rbp), %xmm5, %xmm5   # + A(j-1)
        vmulsd  %xmm1, %xmm5, %xmm5         # t_j
        vaddsd  %xmm5, %xmm3, %xmm3         # t_i + t_j
        vaddsd  8(%rax), %xmm4, %xmm5       # A(k+1) - 2A
        vaddsd  -8(%rax), %xmm5, %xmm5      # + A(k-1)
        vmulsd  %xmm1, %xmm5, %xmm5         # t_k
        vaddsd  %xmm5, %xmm3, %xmm3         # + t_k
        vaddsd  %xmm2, %xmm3, %xmm3         # + A(i,j,k)
        vmovsd  %xmm3, (%rdx)
        addq    $8, %rax
        addq    $8, %rdx
        decq    %rcx
        jne     .kscal

.Lknext:
        addq    %r9, %rsi               # next j row (source)
        addq    %r9, %rdi               # next j row (destination)
        incq    %r8
        cmpq    %rbx, %r8
        jle     .Lj_loop

        incq    %r12
        cmpq    %rbx, %r12
        jle     .Li_loop

        xchgq   %r13, %r14              # swap source/destination generation
        decq    %r11
        jne     .Ltime

        vzeroupper
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
.Lend_heat3d:
        .size   heat3d, .Lend_heat3d - heat3d

        .section .rodata
        .p2align 3
.LCm2:  .double -2.0
.LC125: .double 0.125

        .section .note.GNU-stack,"",@progbits
