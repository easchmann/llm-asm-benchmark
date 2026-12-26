# mm3 :  E = A*B   (ni x nk)(nk x nj) -> ni x nj
#        F = C*D   (nj x nm)(nm x nl) -> nj x nl
#        G = E*F   (ni x nj)(nj x nl) -> ni x nl
#        all row-major, GNU as / AT&T, x86-64 System V, AVX/AVX2 (no AVX-512),
#        leaf function.
#
# Every element is accumulated with the k loop running in increasing order and
# with separate mul + add (no FMA, no reassociation), so the results match the
# reference C loops exactly.
#
# MATMUL macro computes  R = X*Y  with
#      R : p x q   (r15),   X : p x m   (rbx),   Y : m x q   (rbp)
#      r12 = p, r13 = m, r14 = q
#   scratch: rax, rcx, rdx, rsi, rdi, r8-r11, ymm0-ymm4
#   stack slots:   48  rows left in the current row tile
#                  64  R tile pointer        72  X tile pointer
#                  80  rows remaining        88  rows in current tile
#                 104  Y row pointer (k)    112  tail columns (q & 7)
#                 120  8-column blocks      (q >> 3)

        .text

        .macro  MATMUL
        movq    %r14, %r10
        shlq    $3, %r10              # r10 = 8*q  (row stride of R and Y)
        movq    %r13, %r11
        shlq    $3, %r11              # r11 = 8*m  (row stride of X)
        movq    %r14, %rax
        andq    $7, %rax
        movq    %rax, 112(%rsp)       # tail columns = q & 7
        movq    %r14, %rax
        shrq    $3, %rax
        movq    %rax, 120(%rsp)       # full 8-column blocks = q >> 3
        movq    %r15, 64(%rsp)        # R tile pointer
        movq    %rbx, 72(%rsp)        # X tile pointer
        movq    %r12, 80(%rsp)        # rows remaining

.Lmtile\@:
        movq    80(%rsp), %rcx        # rows remaining
        testq   %rcx, %rcx
        jle     .Lmdone\@
        movq    $8, %rax              # tile height
        cmpq    %rcx, %rax            # 8 - rows remaining
        cmovg   %rcx, %rax            # rax = min(8, rows remaining)
        movq    %rax, 88(%rsp)        # rows in this tile

        # ---- zero the rows of R belonging to this tile ----
        xorq    %rax, %rax            # fill value 0.0
        movq    64(%rsp), %rdi
        movq    88(%rsp), %rdx
.Lmzero\@:
        movq    %r14, %rcx
        rep     stosq
        decq    %rdx
        jnz     .Lmzero\@

        # ---- k loop: R = sum_k X[..][k] * Y[k][..] ----
        movq    %rbp, 104(%rsp)       # Y row pointer restarts at k = 0
        xorq    %rax, %rax            # k = 0
.Lmk\@:
        cmpq    %r13, %rax            # k < m ?
        jge     .Lmkend\@

        movq    88(%rsp), %rdx
        movq    %rdx, 48(%rsp)        # rows left in this tile
        movq    64(%rsp), %rcx        # &R[row][0]
        movq    72(%rsp), %rsi        # &X[row][0]
        movq    104(%rsp), %rdi       # &Y[k][0]
.Lmrow\@:
        vbroadcastsd (%rsi, %rax, 8), %ymm4   # X[row][k] broadcast

        movq    %rcx, %r8             # R walking pointer for this row
        movq    %rdi, %r9             # Y walking pointer for this row

        movq    120(%rsp), %rdx       # 8-column blocks
        testq   %rdx, %rdx
        jle     .Lmtail\@
.Lmj\@:
        vmovupd  (%r9), %ymm0         # Y[k][j .. j+3]
        vmovupd  32(%r9), %ymm1       # Y[k][j+4 .. j+7]
        vmulpd   %ymm4, %ymm0, %ymm0
        vmulpd   %ymm4, %ymm1, %ymm1
        vmovupd  (%r8), %ymm2
        vmovupd  32(%r8), %ymm3
        vaddpd   %ymm0, %ymm2, %ymm2
        vaddpd   %ymm1, %ymm3, %ymm3
        vmovupd  %ymm2, (%r8)
        vmovupd  %ymm3, 32(%r8)
        addq     $64, %r8
        addq     $64, %r9
        decq     %rdx
        jnz      .Lmj\@

.Lmtail\@:
        movq    112(%rsp), %rdx       # tail columns
        testq   %rdx, %rdx
        jle     .Lmrowend\@
.Lmt\@:
        vmovsd   (%r9), %xmm0
        vmovsd   (%r8), %xmm2
        vmulsd   %xmm4, %xmm0, %xmm0
        vaddsd   %xmm0, %xmm2, %xmm2
        vmovsd   %xmm2, (%r8)
        addq     $8, %r8
        addq     $8, %r9
        decq     %rdx
        jnz      .Lmt\@

.Lmrowend\@:
        addq     %r10, %rcx           # next R row
        addq     %r11, %rsi           # next X row
        decq     48(%rsp)
        jnz      .Lmrow\@

.Lmrend\@:
        incq     %rax                 # k++
        addq     %r10, 104(%rsp)      # Y row pointer -> &Y[k+1][0]
        jmp      .Lmk\@

.Lmkend\@:
        # advance to the next row tile of R and X
        movq     88(%rsp), %rdx
        imulq    %r10, %rdx
        addq     %rdx, 64(%rsp)       # R tile pointer
        movq     88(%rsp), %rdx
        imulq    %r11, %rdx
        addq     %rdx, 72(%rsp)       # X tile pointer
        movq     88(%rsp), %rdx
        subq     %rdx, 80(%rsp)       # rows remaining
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

        # ----- stack arguments (entry rsp + 8,16,... are now + 184,...) -----
        #   184 A     192 B     200 F     208 C     216 D     224 G

        # ------- E = A * B : (ni x nk)(nk x nj) -> ni x nj -------
        movq    (%rsp), %r12          # p = ni
        movq    16(%rsp), %r13        # m = nk
        movq    8(%rsp), %r14         # q = nj
        movq    40(%rsp), %r15        # R = E
        movq    184(%rsp), %rbx       # X = A
        movq    192(%rsp), %rbp       # Y = B
        MATMUL

        # ------- F = C * D : (nj x nm)(nm x nl) -> nj x nl -------
        movq    8(%rsp), %r12         # p = nj
        movq    32(%rsp), %r13        # m = nm
        movq    24(%rsp), %r14        # q = nl
        movq    200(%rsp), %r15       # R = F
        movq    208(%rsp), %rbx       # X = C
        movq    216(%rsp), %rbp       # Y = D
        MATMUL

        # ------- G = E * F : (ni x nj)(nj x nl) -> ni x nl -------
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
