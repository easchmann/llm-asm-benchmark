# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Phase 1: tmp = alpha * (A * B)        (ni x nk) * (nk x nj) -> ni x nj
# Phase 2: D   = beta * D + tmp * C     (ni x nj) * (nj x nl) -> ni x nl
#
# All matrices row-major. Uses AVX/AVX2 (4 doubles per vector), with scalar
# tails for sizes not divisible by 4. No AVX-512, no external calls.
#
# Stack layout note: integer args 7..9 (B, C, D) are on the stack. On entry,
# the return address is at 8(%rsp) and B/C/D at 16/24/32(%rsp). After six
# pushes (48 bytes) and subq $24, they are at 88/96/104(%rsp).

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $24, %rsp

        #   (%rsp)      : saved nl       88(%rsp) : B
        #   8(%rsp)     : spare          96(%rsp) : C
        #   16(%rsp)    : spare         104(%rsp) : D
        movq    %rcx, (%rsp)            # save nl (rcx is clobbered later)
        movq    88(%rsp), %r15          # r15 = B
        pushq   %r15                    # keep a copy at 8(%rsp)-16... no,
                                        # simpler: store copies in locals
        popq    %r15
        movq    88(%rsp), %rax          # rax = B
        movq    %rax, 8(%rsp)           # stash B copy
        movq    96(%rsp), %rax          # rax = C
        movq    %rax, 16(%rsp)          # stash C copy
        # r15 = B now; D still needs reading (offset 104) after sizes known

        movq    %rdi, %rbx              # rbx = ni
        testq   %rbx, %rbx
        jz      .Ldone
        movq    %rsi, %rbp              # rbp = nj
        movq    %rdx, %r12              # r12 = nk
        movq    %r9, %r13               # r13 = A
        movq    %r8, %r14               # r14 = tmp

        vmovapd %xmm0, %xmm3            # xmm3 = alpha (kept across loops)

# ---------------------------------------------------------------- Phase 1
.Li1:
        # zero current tmp row (nj doubles at r14)
        movq    %rbp, %rcx
.Lz1:
        movq    $0, -8(%r14,%rcx,8)
        decq    %rcx
        jnz     .Lz1

        xorl    %r10d, %r10d            # k = 0
        movq    %r14, %r11              # r11 -> current tmp element
.Lk1:
        vmovsd  (%r13,%r10,8), %xmm2    # A[i][k]
        vmulsd  %xmm3, %xmm2, %xmm2     # A[i][k] * alpha
        vbroadcastsd %xmm2, %ymm2       # broadcast to all lanes

        movq    %r10, %rax
        imulq   %rbp, %rax              # k * nj
        leaq    (%r15,%rax,8), %rdx     # rdx -> &B[k][0]
        movq    %rbp, %rcx              # j = nj

.Lv1:                                   # vector loop: 4 doubles at a time
        cmpq    $4, %rcx
        jb      .Lt1
        vmovupd (%rdx), %ymm0           # B[k][j..j+3]
        vfmadd213pd (%r11), %ymm2, %ymm0  # = B*alphaA + tmp (accumulate)
        vmovupd %ymm0, (%r11)
        addq    $32, %rdx
        addq    $32, %r11
        subq    $4, %rcx
        jmp     .Lv1
.Lt1:
        testq   %rcx, %rcx
        jz      .Lkd1
.Ls1:                                   # scalar tail
        vmovsd  (%rdx), %xmm0
        vmulsd  %xmm2, %xmm0, %xmm0
        vaddsd  (%r11), %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)
        addq    $8, %rdx
        addq    $8, %r11
        decq    %rcx
        jnz     .Ls1
.Lkd1:
        incq    %r10
        cmpq    %r12, %r10
        jb      .Lk1

        leaq    (%r13,%r12,8), %r13     # next A row
        leaq    (%r14,%rbp,8), %r14     # next tmp row
        decq    %rbx
        jnz     .Li1

# ---------------------------------------------------------------- Phase 2
.Lphase2:
        movq    (%rsp), %rcx            # rcx = nl
        testq   %rcx, %rcx
        jz      .Ldone                  # nl == 0 -> nothing left to do
        movq    16(%rsp), %r15          # r15 = C (stashed copy)
        movq    104(%rsp), %r14         # r14 = D (correct stack offset)
        movq    %r8, %r13               # r13 = tmp base
        vbroadcastsd %xmm1, %ymm4       # ymm4 = beta

.LI2:
        # scale current D row (nl doubles at r14) by beta
        movq    %r14, %rsi
        movq    %rcx, %rdx
.Lsc2:
        cmpq    $4, %rdx
        jb      .Lst2
        vmovupd (%rsi), %ymm0
        vmulpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi)
        addq    $32, %rsi
        subq    $4, %rdx
        jmp     .Lsc2
.Lst2:
        testq   %rdx, %rdx
        jz      .Lsd2
.Lss2:
        vmovsd  (%rsi), %xmm0
        vmulsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rsi
        decq    %rdx
        jnz     .Lss2
.Lsd2:

        movq    %r15, %r12              # r12 -> current C row
        movq    %r13, %r11              # r11 -> current tmp element
        movq    %rbp, %r10              # j = nj
.Lj2:
        vmovsd  (%r11), %xmm2           # tmp[i][j]
        vbroadcastsd %xmm2, %ymm2

        movq    %r12, %rdx              # rdx -> current C row
        movq    %r14, %rdi              # rdi -> current D row
        movq    %rcx, %r8               # l = nl
.Ll2:                                   # vector loop: D[l] += tmp[i][j]*C[j][l]
        cmpq    $4, %r8
        jb      .Llt2
        vmovupd (%rdi), %ymm0
        vfmadd231pd (%rdx), %ymm2, %ymm0
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdx
        addq    $32, %rdi
        subq    $4, %r8
        jmp     .Ll2
.Llt2:
        testq   %r8, %r8
        jz      .Lld2
.Lls2:                                  # scalar tail
        vmovsd  (%rdi), %xmm0
        vfmadd231sd (%rdx), %xmm2, %xmm0
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdx
        addq    $8, %rdi
        decq    %r8
        jnz     .Lls2
.Lld2:
        addq    $8, %r11                # next tmp element
        leaq    (%r12,%rcx,8), %r12     # next C row
        decq    %r10
        jnz     .Lj2
.Lin2:
        leaq    (%r14,%rcx,8), %r14     # next D row
        decq    %rbx
        jnz     .LI2

.Ldone:
        vzeroupper
        addq    $24, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm2, .-mm2
