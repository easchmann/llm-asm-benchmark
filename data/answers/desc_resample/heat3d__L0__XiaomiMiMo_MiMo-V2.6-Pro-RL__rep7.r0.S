# void heat3d(long tsteps, long n, double *A, double *B)
#
# System V AMD64 ABI:  rdi = tsteps,  rsi = n,  rdx = A,  rcx = B
#
# A and B are n x n x n double arrays, element (i,j,k) at ((i*n + j)*n + k).
# Every interior point is updated as
#
#    dst = 0.125*Ei + 0.125*Ej + 0.125*Ek + c
#    Ei = (src[i+1][j][k] - 2*src[i][j][k]) + src[i-1][j][k],  ... etc.
#
# Evaluated exactly in the order of the C reference (no FMA is used, so the
# rounding is bit-identical).  The k-loop is vectorised with AVX (4 doubles).
#
# Register map kept across the t-loop:
#   rdi  (macro) = i counter          rbx = n-2 (interior count)
#   rbp          = +row stride  (n*8)   r12 = +plane stride (n*n*8)
#   r14          = -row stride          r13 = -plane stride
#   r15          = tsteps left          0(%rsp) = A, 8(%rsp) = B
# Inside a pass (rcx/rdx loaded from the stack):
#   rcx = source plane ptr (i,0,0)      rdx = dest plane ptr (i,0,0)
#   rsi = source row ptr (i,j,0)        rax = dest row ptr (i,j,0)
#   r8  = running source element ptr    r9  = running dest element ptr
#   rdi = i counter, r10 = j counter, r11 = k counter
#   ymm8 = 0.125 broadcast to 4 doubles (xmm8 low double used for the scalar tail)

        .macro  stencil_pass
        movq    %rbx, %rdi              # i counter = n-2
.Li\@:
        addq    %r12, %rcx              # source plane -> i+1
        addq    %r12, %rdx              # dest   plane -> i+1
        movq    %rbx, %r10              # j counter = n-2
        movq    %rcx, %rsi              # source row (i,0)
        movq    %rdx, %rax              # dest   row (i,0)
        addq    %rbp, %rsi              # -> (i,1)
        addq    %rbp, %rax
.Lj\@:
        leaq    8(%rsi), %r8            # source element (i,j,1)
        leaq    8(%rax), %r9            # dest   element (i,j,1)

        # ---- AVX part: four neighbouring k values per iteration ----
        movq    %rbx, %r11
        shrq    $2, %r11                # vector chunks = (n-2) / 4
        testq   %r11, %r11
        jz      .Lvec_done\@
.Lvec\@:
        vmovupd (%r8), %ymm0                    # c = src[k]
        vaddpd  %ymm0, %ymm0, %ymm1             # 2*c (exact)

        vmovupd (%r8,%r12), %ymm2               # src[i+1]
        vsubpd  %ymm1, %ymm2, %ymm2
        vmovupd (%r8,%r13), %ymm3               # src[i-1]
        vaddpd  %ymm3, %ymm2, %ymm2             # Ei

        vmovupd (%r8,%rbp), %ymm3               # src[j+1]
        vsubpd  %ymm1, %ymm3, %ymm3
        vmovupd (%r8,%r14), %ymm4               # src[j-1]
        vaddpd  %ymm4, %ymm3, %ymm3             # Ej

        vmovupd 8(%r8), %ymm4                   # src[k+1]
        vsubpd  %ymm1, %ymm4, %ymm4
        vmovupd -8(%r8), %ymm5                  # src[k-1]
        vaddpd  %ymm5, %ymm4, %ymm4             # Ek

        vmulpd  %ymm8, %ymm2, %ymm2             # 0.125*Ei
        vmulpd  %ymm8, %ymm3, %ymm3             # 0.125*Ej
        vmulpd  %ymm8, %ymm4, %ymm4             # 0.125*Ek
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm0, %ymm2, %ymm2             # + c
        vmovupd %ymm2, (%r9)

        addq    $32, %r8
        addq    $32, %r9
        decq    %r11
        jnz     .Lvec\@
.Lvec_done\@:

        # ---- scalar tail for the remaining (n-2) % 4 k values ----
        movq    %rbx, %r11
        andq    $3, %r11
        testq   %r11, %r11
        jz      .Lsca_done\@
.Lsca\@:
        vmovsd  (%r8), %xmm0                    # c
        vaddsd  %xmm0, %xmm0, %xmm1             # 2*c

        vmovsd  (%r8,%r12), %xmm2               # src[i+1]
        vsubsd  %xmm1, %xmm2, %xmm2
        vmovsd  (%r8,%r13), %xmm3               # src[i-1]
        vaddsd  %xmm3, %xmm2, %xmm2             # Ei

        vmovsd  (%r8,%rbp), %xmm3               # src[j+1]
        vsubsd  %xmm1, %xmm3, %xmm3
        vmovsd  (%r8,%r14), %xmm4               # src[j-1]
        vaddsd  %xmm4, %xmm3, %xmm3             # Ej

        vmovsd  8(%r8), %xmm4                   # src[k+1]
        vsubsd  %xmm1, %xmm4, %xmm4
        vmovsd  -8(%r8), %xmm5                  # src[k-1]
        vaddsd  %xmm5, %xmm4, %xmm4             # Ek

        vmulsd  %xmm8, %xmm2, %xmm2
        vmulsd  %xmm8, %xmm3, %xmm3
        vmulsd  %xmm8, %xmm4, %xmm4
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm4, %xmm2, %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2             # + c
        vmovsd  %xmm2, (%r9)

        addq    $8, %r8
        addq    $8, %r9
        decq    %r11
        jnz     .Lsca\@
.Lsca_done\@:

        addq    %rbp, %rsi                      # next j (source)
        addq    %rbp, %rax                      # next j (dest)
        decq    %r10
        jnz     .Lj\@
        decq    %rdi
        jnz     .Li\@
        .endm


        .text
        .p2align 4
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        subq    $16, %rsp
        movq    %rdx, (%rsp)            # A
        movq    %rcx, 8(%rsp)           # B

        movq    %rdi, %r15              # tsteps
        leaq    -2(%rsi), %rbx          # rbx = n-2

        movq    %rsi, %rbp
        shlq    $3, %rbp                # rbp =  n*8   (row stride)
        movq    %rbp, %r14
        negq    %r14                    # r14 = -n*8

        movq    %rsi, %r12
        imulq   %rsi, %r12              # r12 = n*n
        shlq    $3, %r12                # r12 =  n*n*8 (plane stride)
        movq    %r12, %r13
        negq    %r13                    # r13 = -n*n*8

        vbroadcastsd .LC0(%rip), %ymm8  # ymm8 = 0.125 (all four lanes)

        testq   %r15, %r15
        jz      .Ldone

.Lt_loop:
        # B <- f(A)
        movq    (%rsp), %rcx            # source = A
        movq    8(%rsp), %rdx           # dest   = B
        stencil_pass

        # A <- f(B)
        movq    8(%rsp), %rcx           # source = B
        movq    (%rsp), %rdx            # dest   = A
        stencil_pass

        decq    %r15
        jnz     .Lt_loop

.Ldone:
        vzeroupper
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d


        .section .rodata
        .align  8
.LC0:
        .double 0.125
