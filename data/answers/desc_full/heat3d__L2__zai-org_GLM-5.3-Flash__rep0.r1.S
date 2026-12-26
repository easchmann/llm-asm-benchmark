# heat3d: 3-D heat equation stencil, two half-steps per timestep.
# B = stencil(A), then A = stencil(B). Interior points only.
#
# long tsteps -> %rdi, long n -> %rsi, double *A -> %rdx, double *B -> %rcx
# GNU as, AT&T syntax, System V ABI, x86-64 Linux.

        .text
        .globl heat3d
        .type  heat3d, @function

        .section .rodata
        .align 32
.Lc025:  .double 0.25, 0.25, 0.25, 0.25      # center coefficient (1 - 6/8)
.Lc0125: .double 0.125, 0.125, 0.125, 0.125  # neighbor coefficient (1/8)

        .text

# ----------------------------------------------------------------------
# HALFSTEP SRC, DST
#   One full sweep: DST[i][j][k] = 0.25*SRC[i][j][k]
#                                + 0.125*(SRC[i+1][j][k] + SRC[i-1][j][k]
#                                       + SRC[i][j+1][k] + SRC[i][j-1][k]
#                                       + SRC[i][j][k+1] + SRC[i][j][k-1])
#   for 1 <= i,j,k <= n-2.  SRC/DST are memory operands holding the
#   array base pointers.  Clobbers rax,rcx,rdx,rsi,rdi,r8-r12.
#   (r13/rbx are left untouched.)
#
#   i-loop working pointers: r8 = &SRC[i][1][0], r9 = &DST[i][1][0],
#   advanced by one plane (r15) per i iteration.  The j-loop pointers
#   rcx/rdx are re-derived from r8/r9 at the top of every i iteration,
#   so no drift accumulates across planes.
# ----------------------------------------------------------------------
.macro HALFSTEP SRC, DST
        movq    \SRC, %r8
        addq    %r15, %r8               # r8 = &SRC[1][0][0]
        addq    %r14, %r8               # r8 = &SRC[1][1][0]
        movq    \DST, %r9
        addq    %r15, %r9
        addq    %r14, %r9               # r9 = &DST[1][1][0]

        movq    -64(%rbp), %r10         # i loop trip count = n-2
1:
        movq    %r8, %rcx               # rcx = &SRC[i][1][0]
        movq    %r9, %rdx               # rdx = &DST[i][1][0]
        movq    -64(%rbp), %r11         # j loop trip count = n-2
2:
        lea     8(%rcx), %rsi           # rsi = &SRC[i][j][1]
        lea     8(%rdx), %rdi           # rdi = &DST[i][j][1]
        movq    -72(%rbp), %rax         # full 4-wide vector chunks
        testq   %rax, %rax
        je      4f
3:                                      # ---- vectorized k loop (4 doubles) ---
        vmovupd (%rsi), %ymm2           # center  k .. k+3
        vmovupd -8(%rsi), %ymm0         # window k-1 .. k+2  (lane m: A[k-1+m])
        vaddpd  8(%rsi), %ymm0, %ymm0   # + window k+1 .. k+4 (lane m: A[k+1+m])
        vaddpd  (%rsi,%r15,1), %ymm0, %ymm0   # + SRC[i+1][j][k..k+3]
        vaddpd  (%rsi,%r14,1), %ymm0, %ymm0   # + SRC[i][j+1][k..k+3]
        movq    %rsi, %r12
        subq    %r15, %r12
        vaddpd  (%r12), %ymm0, %ymm0          # + SRC[i-1][j][k..k+3]
        movq    %rsi, %r12
        subq    %r14, %r12
        vaddpd  (%r12), %ymm0, %ymm0          # + SRC[i][j-1][k..k+3]
        vmulpd  .Lc0125(%rip), %ymm0, %ymm0   # neighbor sum * 0.125
        vmulpd  .Lc025(%rip), %ymm2, %ymm2    # center * 0.25
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        addq    $32, %rsi
        addq    $32, %rdi
        dec     %rax
        jnz     3b
4:                                      # ---- scalar k tail -------------------
        movq    -80(%rbp), %rax         # remaining k count  ((n-2) & 3)
        testq   %rax, %rax
        je      6f
5:
        vmovsd  (%rsi), %xmm2
        vmovsd  -8(%rsi), %xmm0
        vaddsd  8(%rsi), %xmm0, %xmm0
        vaddsd  (%rsi,%r15,1), %xmm0, %xmm0
        vaddsd  (%rsi,%r14,1), %xmm0, %xmm0
        movq    %rsi, %r12
        subq    %r15, %r12
        vaddsd  (%r12), %xmm0, %xmm0
        movq    %rsi, %r12
        subq    %r14, %r12
        vaddsd  (%r12), %xmm0, %xmm0
        vmulsd  .Lc0125(%rip), %xmm0, %xmm0
        vmulsd  .Lc025(%rip), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        dec     %rax
        jnz     5b
6:
        addq    %r14, %rcx              # advance to next j within row i
        addq    %r14, %rdx
        dec     %r11
        jnz     2b
        addq    %r15, %r8               # next i plane
        addq    %r15, %r9
        dec     %r10
        jnz     1b
.endm

# ----------------------------------------------------------------------
heat3d:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $80, %rsp

        # stack frame layout (relative to %rbp); all locals live BELOW the
        # saved registers, which sit at rbp-8 .. rbp-40:
        #  -48 : A
        #  -56 : B
        #  -64 : n-2  (i/j trip counts)
        #  -72 : k chunk count  ((n-2) >> 2)
        #  -80 : k tail count   ((n-2) & 3)

        mov     %rdx, -48(%rbp)         # A
        mov     %rcx, -56(%rbp)         # B
        mov     %rdi, %rbx              # tsteps

        mov     %rsi, %r14
        shl     $3, %r14                # r14 = 8*n   (byte stride along j)
        mov     %r14, %r15
        imul    %rsi, %r15              # r15 = 8*n*n (byte stride along i)

        lea     -2(%rsi), %rax
        mov     %rax, -64(%rbp)         # n-2
        mov     %rax, %rcx
        shr     $2, %rcx
        mov     %rcx, -72(%rbp)         # vector chunk count
        and     $3, %rax
        mov     %rax, -80(%rbp)         # scalar tail count

        vzeroupper                      # clean upper YMM state on entry path

.Ltime_loop:
        HALFSTEP -48(%rbp), -56(%rbp)   # B <- update(A)
        HALFSTEP -56(%rbp), -48(%rbp)   # A <- update(B)

        dec     %rbx
        jnz     .Ltime_loop

        vzeroupper

        add     $80, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size heat3d, .-heat3d

        .section .note.GNU-stack,"",@progbits
