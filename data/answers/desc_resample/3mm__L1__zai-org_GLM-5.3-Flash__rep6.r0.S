# ---------------------------------------------------------------------------
# mm3 (x86-64, System V ABI, GNU as, AT&T syntax, AVX)
#
# Computes:
#   E (ni x nj)  = A (ni x nk) * B (nk x nj)
#   F (nj x nl)  = C (nj x nm) * D (nm x nl)
#   G (ni x nl)  = E (ni x nj) * F (nj x nl)
#
# Stack/argument layout at entry (System V):
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
#   8(%rsp)  = A    16(%rsp) = B    24(%rsp) = F
#   32(%rsp) = C    40(%rsp) = D    48(%rsp) = G
# ---------------------------------------------------------------------------

    .text
    .p2align 4
    .globl mm3
    .type mm3, @function

# ---------------------------------------------------------------------------
# macro MATMUL : Out = A * B
#   inputs:  %rdi = A (rows x inner), %rsi = B (inner x cols),
#            %rdx = Out (rows x cols),
#            %rcx = rows, %r8 = inner, %r9 = cols
#   clobbers: rax, rbx, rbp, r10, r11, r12, r13, rdx, rdi, rsi, ymm0-ymm2
#   (does not modify the stack, %r8, %r9, %r14, %r15)
#
#   Algorithm per row i of Out (row pointer auto-advances):
#     zero Out row,
#     for k = 0..inner-1:  accumulate  A[i][k] * B[k][j]  into Out[i][j]
#     (inner loop over j is vectorized, 4 doubles per iteration, scalar tail)
# ---------------------------------------------------------------------------
.macro MATMUL
    movq    %rcx, %rbp              # row counter
    movq    %r9, %r13
    shlq    $3, %r13                # row stride (bytes) of B and Out = cols*8
.Lrow\@:
    # ---- zero current Out row -------------------------------------------
    movq    %rdx, %rax
    movq    %r9, %r10
    vxorpd  %ymm2, %ymm2, %ymm2
.Lz\@:
    cmpq    $4, %r10
    jb      .Lzt\@
    vmovups %ymm2, (%rax)
    addq    $32, %rax
    subq    $4, %r10
    jmp     .Lz\@
.Lzt\@:
    testq   %r10, %r10
    jz      .Lkstart\@
    vmovsd  %xmm2, (%rax)
    addq    $8, %rax
    decq    %r10
    jnz     .Lzt\@
.Lkstart\@:
    xorl    %r11d, %r11d            # k = 0
.Lk\@:
    vbroadcastsd (%rdi), %ymm0     # broadcast A[i][k]
    addq    $8, %rdi                # advance to next A element (== next row after k-loop)
    movq    %r11, %rax
    imulq   %r13, %rax
    leaq    (%rsi,%rax), %rbx       # rbx = &B[k][0]
    movq    %rdx, %r12              # r12 = &Out[i][0]
    movq    %r9, %r10               # j counter
.Lj\@:
    cmpq    $4, %r10
    jb      .Lt\@
    vmovups (%rbx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovups (%r12), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovups %ymm2, (%r12)
    addq    $32, %rbx
    addq    $32, %r12
    subq    $4, %r10
    jmp     .Lj\@
.Lt\@:
    testq   %r10, %r10
    jz      .Lkdone\@
    vmovsd  (%rbx), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r12), %xmm1, %xmm1
    vmovsd  %xmm1, (%r12)
    addq    $8, %rbx
    addq    $8, %r12
    decq    %r10
    jnz     .Lt\@
.Lkdone\@:
    incq    %r11
    cmpq    %r8, %r11
    jb      .Lk\@
    addq    %r13, %rdx              # advance to next Out row
    decq    %rbp
    jnz     .Lrow\@
.endm

# ---------------------------------------------------------------------------
mm3:
    # save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # spill sizes and E pointer; rsp = entry_rsp - 96 afterwards
    # (rsp-relative): E=0, nm=8, nl=16, nk=24, nj=32, ni=40,
    #                 ret=96, A=104, B=112, F=120, C=128, D=136, G=144
    pushq   %rdi                    # ni
    pushq   %rsi                    # nj
    pushq   %rdx                    # nk
    pushq   %rcx                    # nl
    pushq   %r8                     # nm
    pushq   %r9                     # E

    # -------------------- E = A * B : (ni x nk) * (nk x nj) ---------------
    movq    104(%rsp), %rdi         # A
    movq    112(%rsp), %rsi         # B
    movq    0(%rsp),   %rdx         # E
    movq    40(%rsp),  %rcx         # rows = ni
    movq    32(%rsp),  %r9          # cols = nj
    movq    24(%rsp),  %r8          # inner = nk
    MATMUL

    # -------------------- F = C * D : (nj x nm) * (nm x nl) ---------------
    movq    128(%rsp), %rdi         # C
    movq    136(%rsp), %rsi         # D
    movq    120(%rsp), %rdx         # F
    movq    32(%rsp),  %rcx         # rows = nj
    movq    16(%rsp),  %r9          # cols = nl
    movq    8(%rsp),   %r8          # inner = nm
    MATMUL

    # -------------------- G = E * F : (ni x nj) * (nj x nl) ---------------
    movq    0(%rsp),   %rdi         # E
    movq    120(%rsp), %rsi         # F
    movq    144(%rsp), %rdx         # G
    movq    40(%rsp),  %rcx         # rows = ni
    movq    16(%rsp),  %r9          # cols = nl
    movq    32(%rsp),  %r8          # inner = nj
    MATMUL

    vzeroupper
    addq    $48, %rsp               # drop spilled sizes
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm3, .-mm3
