# mm3 :  E = A*B (ni x nk)(nk x nj),  F = C*D (nj x nm)(nm x nl),
#        G = E*F (ni x nj)(nj x nl)   -- all row major, GNU as / AT&T,
#        x86-64 System V, AVX/AVX2 (no AVX-512), leaf function.
#
# The accumulation order in each element of the inner (k) loops is kept
# strictly increasing, and every product/sum is executed as an exact
# round-to-nearest mul + add pair (no FMA, no reassociation), so the
# results are bit-identical to the reference C loops.
#
# MATMUL is the generic kernel computing  R = X*Y  where
#   R : p x q (result, fully written),  X : p x m ,  Y : m x q.
# Kernel registers (set up by the caller before expanding MATMUL):
#     r12 = p , r13 = m , r14 = q , r15 = R , rbx = X , rbp = Y
# Scratch: rax,rcx,rdx,rsi,rdi,r8-r11 , ymm0-ymm6, and stack slots
#   64(%rsp) R tile row pointer,  72(%rsp) X tile row pointer,
#   80(%rsp) rows left,          88(%rsp) rows in tile,
#   96(%rsp) k counter,         104(%rsp) Y row pointer,
#   112(%rsp) tail column count.

        .text

        .macro  MATMUL
        movq    %r14, %r10
        shlq    $3, %r10              # r10 = q*8  (row stride of R and Y)
        movq    %r13, %r11
        shlq    $3, %r11              # r11 = m*8  (row stride of X)
        movq    %r14, %rax
        andq    $7, %rax
        movq    %rax, 112(%rsp)       # tail columns  (q & 7)
        movq    %r15, 64(%rsp)        # R row pointer
        movq    %rbx, 72(%rsp)        # X row pointer
        movq    %r12, 80(%rsp)        # rows remaining
        movq    %rbp, 104(%rsp)       # Y row pointer (k = 0)

.Lmtile\@:
        movq    80(%rsp), %rcx        # rows remaining
        testq   %rcx, %rcx
        jle     .Lmdone\@
        movq    $8, %rax              # tile height
        cmpq    %rcx, %rax            # 8 - remaining
        cmovge  %rcx, %rax            # rax = min(8, remaining)
        movq    %rax, 88(%rsp)        # rows in this tile

        # ---- zero the R tile (rows are contiguous within R) ----
        xorl    %eax, %eax
        movq    %r14, %r8             # q
        movq    64(%rsp), %rdi
        movq    88(%rsp), %rdx
.Lmzero\@:
        testq   %rdx, %rdx
        jle     .Lmzdone\@
        movq    %r8, %rcx
        rep     stosq
        decq    %rdx
        jmp     .Lmzero\@
.Lmzdone\@:

        movq    $0, 96(%rsp)          # k = 0
.Lmk\@:
        movq    96(%rsp), %rax
        cmpq    %r13, %rax            # k < m ?
        jge     .Lmkend\@

        movq    64(%rsp), %rcx        # &R[row][0]
        movq    72(%rsp), %rsi        # &X[row][0]
        movq    88(%rsp), %rax        # rows left in tile
        movq    104(%rsp), %rdi       # &Y[k][0]
.Lmrow\@:
        testq   %rax, %rax
        jle     .Lmrend\@

        # broadcast X[row][k]
        movq    96(%rsp), %rdx
        shlq    $3, %rdx
        addq    %rsi, %rdx
        vbroadcastsd (%rdx), %ymm4

        movq    %rcx, %r8             # &R[row][j]
        movq    %rdi, %r9             # &Y[k][j]
        movq    %r14, %rdx
        shrq    $3, %rdx              # number of 8-column blocks
        testq   %rdx, %rdx
        jle     .Lmtail\@
.Lmj\@:
        vmovupd  (%r9), %ymm0         # Y[k][j .. j+3]
        vmovupd  32(%r9), %ymm1       # Y[k][j+4 .. j+7]
        vmulpd   %ymm4, %ymm0, %ymm2
        vmulpd   %ymm4, %ymm1, %ymm3
        vmovupd  (%r8), %ymm5
        vmovupd  32(%r8), %ymm6
        vaddpd   %ymm2, %ymm5, %ymm5
        vaddpd   %ymm3, %ymm6, %ymm6
        vmovupd  %ymm5, (%r8)
        vmovupd  %ymm6, 32(%r8)
        addq     $64, %r8
        addq     $64, %r9
        decq     %rdx
        jnz      .Lmj\@

.Lmtail\@:
        movq    112(%rsp), %rdx       # tail columns
        testq   %rdx, %rdx
        jle     .Lmtend\@
.Lmt\@:
        vmovsd   (%r9), %xmm0
        vmovsd   (%r8), %xmm1
        vmulsd   %xmm4, %xmm0, %xmm2
        vaddsd   %xmm2, %xmm1, %xmm1
        vmovsd   %xmm1, (%r8)
        addq     $8, %r8
        addq     $8, %r9
        decq     %rdx
        jnz      .Lmt\@

.Lmtend\@:
        addq     %r10, %rcx           # next R row
        addq     %r11, %rsi           # next X row
        decq     %rax
        jmp      .Lmrow\@
.Lmrend\@:

        movq     96(%rsp), %rax       # k++
        incq     %rax
        movq     %rax, 96(%rsp)
        addq     %r10, 104(%rsp)      # Y row pointer -> k+1
        jmp      .Lmk\@

.Lmkend\@:
        # advance to the next row tile
        movq     88(%rsp), %rax
        imulq    %r10, %rax
        addq     %rax, 64(%rsp)       # R tile row pointer
        movq     88(%rsp), %rax
        imulq    %r11, %rax
        addq     %rax, 72(%rsp)       # X tile row pointer
        movq     88(%rsp), %rax
        subq     %rax, 80(%rsp)       # rows remaining
        jmp      .Lmtile\@
.Lmdone\@:
        .endm

        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $128, %rsp

        movq    %rdi, (%rsp)          # ni
        movq    %rsi, 8(%rsp)         # nj
        movq    %rdx, 16(%rsp)        # nk
        movq    %rcx, 24(%rsp)        # nl
        movq    %r8,  32(%rsp)        # nm
        movq    %r9,  40(%rsp)        # E

        # ------- E = A * B  :  (ni x nk)(nk x nj) -> ni x nj -------
        movq    (%rsp), %r12          # p = ni
        movq    16(%rsp), %r13        # m = nk
        movq    8(%rsp), %r14         # q = nj
        movq    40(%rsp), %r15        # R = E
        movq    184(%rsp), %rbx       # X = A
        movq    192(%rsp), %rbp       # Y = B
        MATMUL

        # ------- F = C * D  :  (nj x nm)(nm x nl) -> nj x nl -------
        movq    8(%rsp), %r12         # p = nj
        movq    32(%rsp), %r13        # m = nm
        movq    24(%rsp), %r14        # q = nl
        movq    200(%rsp), %r15       # R = F
        movq    208(%rsp), %rbx       # X = C
        movq    216(%rsp), %rbp       # Y = D
        MATMUL

        # ------- G = E * F  :  (ni x nj)(nj x nl) -> ni x nl -------
        movq    (%rsp), %r12          # p = ni
        movq    8(%rsp), %r13         # m = nj
        movq    24(%rsp), %r14        # q = nl
        movq    224(%rsp), %r15       # R = G
        movq    40(%rsp), %rbx        # X = E
        movq    200(%rsp), %rbp       # Y = F
        MATMUL

        vzeroupper
        addq    $128, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
