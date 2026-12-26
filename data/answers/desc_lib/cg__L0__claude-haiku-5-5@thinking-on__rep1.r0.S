/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * x86-64 GNU as, AT&T syntax, System V ABI. Scalar SSE2 only.
 */

    .text
    .globl  cg
    .type   cg, @function

/*
 * APPLY U, V : v = A*u on an nx x ny x nz grid (7-point stencil).
 * Uses the frame locals NX(0), NY(8), NZ(16), PLANE(24) = ny*nz.
 * Clobbers rax, rcx, rdx, rdi, rsi, r8-r11, xmm0.
 * Preserves U and V (must not be one of those registers).
 */
    .macro APPLY U, V
    movq    0(%rsp), %r8            # nx
    movq    8(%rsp), %r9            # ny
    movq    16(%rsp), %r10          # nz
    movq    24(%rsp), %r11          # ny*nz
    xorq    %rdi, %rdi              # i = 0
.Lai\@:
    cmpq    %r8, %rdi
    jge     .Lad\@
    xorq    %rsi, %rsi              # j = 0
.Laj\@:
    cmpq    %r9, %rsi
    jge     .Lai_end\@
    movq    %rdi, %rax
    imulq   %r11, %rax              # i*ny*nz
    movq    %rsi, %rcx
    imulq   %r10, %rcx              # j*nz
    addq    %rcx, %rax              # rax = c for k = 0
    xorq    %rdx, %rdx              # k = 0
.Lak\@:
    cmpq    %r10, %rdx
    jge     .Laj_end\@
    movsd   (\U,%rax,8), %xmm0
    mulsd   six(%rip), %xmm0        # s = 6*u[c]

    testq   %rdi, %rdi              # i > 0 : c - ny*nz
    jz      .Ls1\@
    movq    %rax, %rcx
    subq    %r11, %rcx
    subsd   (\U,%rcx,8), %xmm0
.Ls1\@:
    leaq    1(%rdi), %rcx           # i < nx-1 : c + ny*nz
    cmpq    %r8, %rcx
    jge     .Ls2\@
    movq    %rax, %rcx
    addq    %r11, %rcx
    subsd   (\U,%rcx,8), %xmm0
.Ls2\@:
    testq   %rsi, %rsi              # j > 0 : c - nz
    jz      .Ls3\@
    movq    %rax, %rcx
    subq    %r10, %rcx
    subsd   (\U,%rcx,8), %xmm0
.Ls3\@:
    leaq    1(%rsi), %rcx           # j < ny-1 : c + nz
    cmpq    %r9, %rcx
    jge     .Ls4\@
    movq    %rax, %rcx
    addq    %r10, %rcx
    subsd   (\U,%rcx,8), %xmm0
.Ls4\@:
    testq   %rdx, %rdx              # k > 0 : c - 1
    jz      .Ls5\@
    leaq    -1(%rax), %rcx
    subsd   (\U,%rcx,8), %xmm0
.Ls5\@:
    leaq    1(%rdx), %rcx           # k < nz-1 : c + 1
    cmpq    %r10, %rcx
    jge     .Ls6\@
    leaq    1(%rax), %rcx
    subsd   (\U,%rcx,8), %xmm0
.Ls6\@:
    movsd   %xmm0, (\V,%rax,8)
    incq    %rax
    incq    %rdx
    jmp     .Lak\@
.Laj_end\@:
    incq    %rsi
    jmp     .Laj\@
.Lai_end\@:
    incq    %rdi
    jmp     .Lai\@
.Lad\@:
    .endm

/*
 * DOT A, B : xmm0 = sum_{i<n} A[i]*B[i]  (n in rbx)
 * Clobbers rcx, xmm0, xmm1.
 */
    .macro DOT A, B
    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx
.Ldot\@:
    cmpq    %rbx, %rcx
    jge     .Ldot_end\@
    movsd   (\A,%rcx,8), %xmm1
    mulsd   (\B,%rcx,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Ldot\@
.Ldot_end\@:
    .endm

cg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    56(%rsp), %r12          # work (7th argument)
    subq    $80, %rsp

    # locals: 0 NX, 8 NY, 16 NZ, 24 PLANE, 32 ITERS, 40 RR,
    #         48 ALPHA(unused), 56 BETA(unused), 64 IT
    movq    %rdi, 0(%rsp)
    movq    %rsi, 8(%rsp)
    movq    %rdx, 16(%rsp)
    movq    %rcx, 32(%rsp)
    movq    %rsi, %rax
    imulq   %rdx, %rax              # ny*nz
    movq    %rax, 24(%rsp)
    imulq   %rdi, %rax              # n = nx*ny*nz
    movq    %rax, %rbx              # rbx = n

    movq    %r8, %rbp               # b
    movq    %r9, %r15               # x
    leaq    (%r12,%rbx,8), %r13     # p = work + n
    leaq    (%r13,%rbx,8), %r14     # q = work + 2n

    # q = A*x
    APPLY   %r15, %r14

    # r = b - q ; p = r
    xorq    %rcx, %rcx
.Lpre:
    cmpq    %rbx, %rcx
    jge     .Lpre_end
    movsd   (%rbp,%rcx,8), %xmm0
    subsd   (%r14,%rcx,8), %xmm0
    movsd   %xmm0, (%r12,%rcx,8)
    movsd   %xmm0, (%r13,%rcx,8)
    incq    %rcx
    jmp     .Lpre
.Lpre_end:

    # rr = r . r
    DOT     %r12, %r12
    movsd   %xmm0, 40(%rsp)

    movq    $0, 64(%rsp)
.Lmain:
    movq    64(%rsp), %rax
    cmpq    32(%rsp), %rax
    jge     .Lfin
    incq    64(%rsp)

    # q = A*p
    APPLY   %r13, %r14

    # alpha = rr / (p . q)
    DOT     %r13, %r14              # xmm0 = p.q
    movsd   40(%rsp), %xmm1         # rr
    divsd   %xmm0, %xmm1
    movapd  %xmm1, %xmm8            # xmm8 = alpha

    # x += alpha*p ; r -= alpha*q
    xorq    %rcx, %rcx
.Lupd:
    cmpq    %rbx, %rcx
    jge     .Lupd_end
    movapd  %xmm8, %xmm0
    mulsd   (%r13,%rcx,8), %xmm0
    addsd   (%r15,%rcx,8), %xmm0
    movsd   %xmm0, (%r15,%rcx,8)
    movapd  %xmm8, %xmm1
    mulsd   (%r14,%rcx,8), %xmm1
    movsd   (%r12,%rcx,8), %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm2, (%r12,%rcx,8)
    incq    %rcx
    jmp     .Lupd
.Lupd_end:

    # rr_new = r . r ; beta = rr_new / rr ; rr = rr_new
    DOT     %r12, %r12              # xmm0 = rr_new
    movapd  %xmm0, %xmm2
    movsd   40(%rsp), %xmm1         # rr old
    divsd   %xmm1, %xmm2
    movapd  %xmm2, %xmm9            # xmm9 = beta
    movsd   %xmm0, 40(%rsp)

    # p = r + beta*p
    xorq    %rcx, %rcx
.Lpu:
    cmpq    %rbx, %rcx
    jge     .Lpu_end
    movapd  %xmm9, %xmm0
    mulsd   (%r13,%rcx,8), %xmm0
    addsd   (%r12,%rcx,8), %xmm0
    movsd   %xmm0, (%r13,%rcx,8)
    incq    %rcx
    jmp     .Lpu
.Lpu_end:
    jmp     .Lmain

.Lfin:
    movsd   40(%rsp), %xmm0         # return rr
    addq    $80, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   cg, .-cg

    .section .rodata
    .align  8
six:
    .double 6.0

    .section .note.GNU-stack,"",@progbits
