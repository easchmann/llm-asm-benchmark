    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Per interior point:
#   dst(i,j,k) = 0.125*( src(i+1,j,k)+src(i-1,j,k)
#                      + src(i,j+1,k)+src(i,j-1,k)
#                      + src(i,j,k+1)+src(i,j,k-1) )
#              + (1.0 - 6*0.125) * src(i,j,k)
#              = 0.125*sum6 - 0.25*center
#
# Phase 1: src=A dst=B.  Phase 2: src=B dst=A.  Repeat tsteps times.

# ---------------------------------------------------------------
# SWEEP macro: one full i/j/k pass.
#   src = \s (register), dst = \d (register)  -- both preserved
#   clobbers: rax, r10, r11, r12, r13, r14, r15, rbx, rbp, ymm0-5
#   reads: rsi = n, ymm14 = 0.125, ymm15 = -0.25
#          stack: SJ, SI, OFF111, KVEC, KTAIL, TAILOFF, ICNT, JCNT
# ---------------------------------------------------------------
.macro SWEEP s, d, tag
    movq    SI(%rsp), %r14              # i stride (bytes) = 8*n*n
    movq    SJ(%rsp), %r13              # j stride (bytes) = 8*n

    movq    %rsi, %rax
    subq    $2, %rax
    movq    %rax, ICNT(%rsp)            # i count = n-2  (>=1)

    movq    \s, %r10
    addq    OFF111(%rsp), %r10          # src -> element (1,1,1)
    movq    \d, %r11
    addq    OFF111(%rsp), %r11          # dst -> element (1,1,1)

    .p2align 4
.Li_loop\tag:
    movq    %rsi, %rax
    subq    $2, %rax
    movq    %rax, JCNT(%rsp)            # j count = n-2  (>=1)

    .p2align 4
.Lj_loop\tag:
    # Row pointers for this (i,j) line, positioned at k = 1.
    movq    %r10, %rax                  # center       (i,   j,   k)
    movq    %r10, %r12
    subq    %r14, %r12                  # (i-1, j, k)
    movq    %r10, %rbx
    addq    %r14, %rbx                  # (i+1, j, k)
    movq    %r10, %rbp
    subq    %r13, %rbp                  # (i, j-1, k)
    movq    %r10, %rcx
    addq    %r13, %rcx                  # (i, j+1, k)

    movq    KVEC(%rsp), %r15            # number of k handled by vector loop
    testq   %r15, %r15
    je      .Lk_scalar_only\tag

    xorl    %edx, %edx                  # byte offset within row
    .p2align 4
.Lk_vec\tag:
    vmovupd (%rax,%rdx), %ymm1                  # center
    vmovupd 8(%rax,%rdx), %ymm2                 # k+1
    vaddpd  -8(%rax,%rdx), %ymm2, %ymm2         # + k-1
    vmovupd (%rbx,%rdx), %ymm3                  # i+1
    vaddpd  (%r12,%rdx), %ymm3, %ymm3           # + i-1
    vmovupd (%rcx,%rdx), %ymm4                  # j+1
    vaddpd  (%rbp,%rdx), %ymm4, %ymm4           # + j-1
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2                 # sum of 6 neighbours
    vmulpd  %ymm14, %ymm2, %ymm2                #  0.125 * sum6
    vmulpd  %ymm15, %ymm1, %ymm1                # -0.25  * center
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rdx)

    addq    $32, %rdx
    subq    $4, %r15
    jne     .Lk_vec\tag

    movq    KTAIL(%rsp), %r15           # leftover k (0..3)
    testq   %r15, %r15
    je      .Lk_done\tag
    movq    TAILOFF(%rsp), %rdx         # byte offset of first leftover k
    jmp     .Lk_scalar\tag

.Lk_scalar_only\tag:
    movq    KTAIL(%rsp), %r15           # = n-2 when n-2 < 4
    xorl    %edx, %edx

    .p2align 4
.Lk_scalar\tag:
    vmovsd  (%rax,%rdx), %xmm1                  # center
    vmovsd  8(%rax,%rdx), %xmm2                 # k+1
    vaddsd  -8(%rax,%rdx), %xmm2, %xmm2         # + k-1
    vmovsd  (%rbx,%rdx), %xmm3                  # i+1
    vaddsd  (%r12,%rdx), %xmm3, %xmm3           # + i-1
    vmovsd  (%rcx,%rdx), %xmm4                  # j+1
    vaddsd  (%rbp,%rdx), %xmm4, %xmm4           # + j-1
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vmulsd  %xmm14, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rdx)

    addq    $8, %rdx
    decq    %r15
    jne     .Lk_scalar\tag

.Lk_done\tag:
    addq    %r13, %r10                  # advance to next j line
    addq    %r13, %r11
    decq    JCNT(%rsp)
    jne     .Lj_loop\tag

    # After n-2 j steps we are at j = n-1; skip 2 rows to reach
    # (i+1, 1, 1):  advance by si - (n-2)*sj = si - sj*(n-2).
    movq    %r14, %rax
    movq    %rsi, %r15
    subq    $2, %r15
    imulq   %r13, %r15
    subq    %r15, %rax                  # delta = si - (n-2)*sj
    addq    %rax, %r10
    addq    %rax, %r11
    decq    ICNT(%rsp)
    jne     .Li_loop\tag
.endm

# ---------------- stack frame slot offsets (rsp-relative) -------
    .set    SJ,      0
    .set    SI,      8
    .set    OFF111,  16
    .set    KVEC,    24
    .set    KTAIL,   32
    .set    TAILOFF, 40
    .set    ICNT,    48
    .set    JCNT,    56
    .set    TREM,    64
    .set    PA,      72
    .set    PB,      80
    .set    FRAME,   96

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $FRAME, %rsp

    cmpq    $3, %rsi                    # n < 3 -> no interior points
    jl      .Ldone
    testq   %rdi, %rdi                  # tsteps <= 0 -> nothing to do
    jle     .Ldone

    movq    %rdi, TREM(%rsp)            # timesteps remaining
    movq    %rdx, PA(%rsp)              # A
    movq    %rcx, PB(%rsp)              # B

    movq    %rsi, %rax                  # sj = 8*n
    shlq    $3, %rax
    movq    %rax, SJ(%rsp)

    movq    %rsi, %rax                  # si = 8*n*n
    imulq   %rsi, %rax
    shlq    $3, %rax
    movq    %rax, SI(%rsp)

    movq    %rsi, %rax                  # byte offset of (1,1,1)
    incq    %rax                        #   = ((n+1)*n + 1) * 8
    imulq   %rsi, %rax
    incq    %rax
    shlq    $3, %rax
    movq    %rax, OFF111(%rsp)

    movq    %rsi, %rax
    subq    $2, %rax                    # kcount = n-2 >= 1
    cmpq    $4, %rax
    jl      .Lsmall_k

    movq    %rax, %rbx
    andq    $-4, %rbx
    movq    %rbx, KVEC(%rsp)            # vectorised k count
    movq    %rbx, %rcx
    shlq    $3, %rcx
    movq    %rcx, TAILOFF(%rsp)         # byte offset of scalar tail
    movq    %rax, %rbx
    andq    $3, %rbx
    movq    %rbx, KTAIL(%rsp)           # 0..3 leftover
    jmp     .Lsetup_done

.Lsmall_k:                              # n-2 is 1, 2 or 3: all scalar
    movq    $0, KVEC(%rsp)
    movq    %rax, KTAIL(%rsp)
    movq    $0, TAILOFF(%rsp)

.Lsetup_done:
    vbroadcastsd .Lc125(%rip), %ymm14   #  0.125
    vbroadcastsd .Lcm25(%rip), %ymm15   # -0.25

    .p2align 4
.Ltstep:
    movq    PA(%rsp), %r8               # phase 1: src = A, dst = B
    movq    PB(%rsp), %r9
    SWEEP   %r8, %r9, _ab

    movq    PB(%rsp), %r8               # phase 2: src = B, dst = A
    movq    PA(%rsp), %r9
    SWEEP   %r8, %r9, _ba

    decq    TREM(%rsp)
    jne     .Ltstep

    vzeroupper
.Ldone:
    addq    $FRAME, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.Lc125:
    .double 0.125
.Lcm25:
    .double -0.25

    .section .note.GNU-stack,"",@progbits
