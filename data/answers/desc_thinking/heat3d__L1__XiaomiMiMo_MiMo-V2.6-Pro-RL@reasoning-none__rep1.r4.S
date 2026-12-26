    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi=tsteps, rsi=n, rdx=A, rcx=B

heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                # keep %rsp 16-byte aligned before call

    movq    %rdi, %r15              # r15 = tsteps
    movq    %rsi, %rbx              # rbx = n

    cmpq    $3, %rbx
    jl      .Lexit
    testq   %r15, %r15
    jle     .Lexit

    leaq    (,%rbx,8), %r12         # r12 = s1 = 8*n
    movq    %rbx, %rax
    imulq   %rbx, %rax
    leaq    (,%rax,8), %r9          # r9  = s2 = 8*n*n
    movq    %rdx, %r13              # r13 = A
    movq    %rcx, %r14              # r14 = B

.Lts_loop:
    movq    %r13, %rdi
    movq    %r14, %rsi
    call    .Lpass
    movq    %r14, %rdi
    movq    %r13, %rsi
    call    .Lpass
    decq    %r15
    jnz     .Lts_loop

.Lexit:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

#----------------------------------------------------------------------
# .Lpass(src=rdi, dst=rsi)
#
# Preserved registers across calls (must remain valid to caller):
#   rbx (n), r9 (s2), r12 (s1), r13 (A), r14 (B), r15 (tsteps)
#
# Uses its own frame pointer to stash:
#   -8(%rbp): src base
#   -16(%rbp): dst base
#   -24(%rbp): i
#   -32(%rbp): j
#
# Inner loop vectorized along k: processes two doubles per iteration
# using SSE2 (movups/addpd/subpd/mulpd).  Because 0.125 is an exact power
# of two and the per-triple order of operations matches the C expression
# exactly (each triple is weighted by 0.125), the result should agree
# bit-for-bit with a straightforward scalar implementation of the
# specification.
#----------------------------------------------------------------------

.Lpass:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $32, %rsp

    movq    %rdi, -8(%rbp)          # src base
    movq    %rsi, -16(%rbp)         # dst base
    movq    $1, -24(%rbp)           # i = 1

.Lpass_i:
    movq    -24(%rbp), %rax
    movq    %rbx, %rcx
    decq    %rcx                    # rcx = n-1
    cmpq    %rcx, %rax
    jge     .Lpass_done             # i: 1..n-2

    movq    %rax, %rcx
    imulq   %r9, %rcx               # rcx = i*s2
    movq    -8(%rbp), %r10
    addq    %rcx, %r10              # r10 = &src[i][0][0]
    movq    -16(%rbp), %r11
    addq    %rcx, %r11              # r11 = &dst[i][0][0]

    movq    $1, -32(%rbp)           # j = 1

.Lpass_j:
    movq    -32(%rbp), %rax
    movq    %rbx, %rdx
    decq    %rdx                    # rdx = n-1
    cmpq    %rdx, %rax
    jge     .Lpass_inext            # j: 1..n-2

    movq    %rax, %rcx
    imulq   %r12, %rcx              # rcx = j*s1
    movq    %r10, %rsi
    addq    %rcx, %rsi              # rsi = &src[i][j][0]
    movq    %r11, %rdi
    addq    %rcx, %rdi              # rdi = &dst[i][j][0]

    # Determine vector / scalar split for k = 1..n-2
    movq    %rbx, %rdx
    subq    $2, %rdx                # rdx = n-2 (k count)
    movq    %rdx, %r8
    shrq    $1, %r8                 # r8  = number of vector iterations
    testq   %r8, %r8
    jz      .Lpass_scal

.Lpass_vec:
    # xmm0 = cur   (k, k+1)   at 8(%rsi)
    # xmm1 = west  (k-1, k)   at 0(%rsi)
    # xmm2 = east  (k+1, k+2) at 16(%rsi)
    movups  8(%rsi), %xmm0
    movups  (%rsi), %xmm1
    movups  16(%rsi), %xmm2

    leaq    8(%rsi), %rcx           # rcx = &cur[0]

    movq    %rcx, %rax
    subq    %r12, %rax
    movups  (%rax), %xmm3           # north  (j-1)

    movq    %rcx, %rax
    addq    %r12, %rax
    movups  (%rax), %xmm4           # south  (j+1)

    movq    %rcx, %rax
    subq    %r9, %rax
    movups  (%rax), %xmm5           # top    (i-1)

    movq    %rcx, %rax
    addq    %r9, %rax
    movups  (%rax), %xmm6           # bot    (i+1)

    # Load 0.125 and replicate to both lanes.
    movsd   .Lc0125(%rip), %xmm7
    unpcklpd %xmm7, %xmm7

    # v = cur + 0.125*(top - 2*cur + bot)
    #              + 0.125*(north - 2*cur + south)
    #              + 0.125*(west - 2*cur + east)
    movaps  %xmm0, %xmm8
    addpd   %xmm8, %xmm8            # 2*cur
    movaps  %xmm5, %xmm9
    subpd   %xmm8, %xmm9            # top - 2*cur
    addpd   %xmm6, %xmm9            # + bot
    mulpd   %xmm7, %xmm9

    movaps  %xmm0, %xmm8
    addpd   %xmm8, %xmm8            # 2*cur
    movaps  %xmm3, %xmm10
    subpd   %xmm8, %xmm10           # north - 2*cur
    addpd   %xmm4, %xmm10           # + south
    mulpd   %xmm7, %xmm10

    movaps  %xmm0, %xmm8
    addpd   %xmm8, %xmm8            # 2*cur
    movaps  %xmm1, %xmm11
    subpd   %xmm8, %xmm11           # west - 2*cur
    addpd   %xmm2, %xmm11           # + east
    mulpd   %xmm7, %xmm11

    addpd   %xmm9, %xmm0
    addpd   %xmm10, %xmm0
    addpd   %xmm11, %xmm0

    movups  %xmm0, 8(%rdi)          # store B[i][j][k], B[i][j][k+1]

    addq    $16, %rsi
    addq    $16, %rdi
    decq    %r8
    jnz     .Lpass_vec

.Lpass_scal:
    # scalar tail: at most one leftover k (n-2 odd)
    movq    %rbx, %rax
    subq    $2, %rax
    andq    $1, %rax
    testq   %rax, %rax
    jz      .Lpass_kdone

    movsd   8(%rsi), %xmm0
    movsd   (%rsi), %xmm1
    movsd   16(%rsi), %xmm2

    leaq    8(%rsi), %rcx

    movq    %rcx, %rax
    subq    %r12, %rax
    movsd   (%rax), %xmm3

    movq    %rcx, %rax
    addq    %r12, %rax
    movsd   (%rax), %xmm4

    movq    %rcx, %rax
    subq    %r9, %rax
    movsd   (%rax), %xmm5

    movq    %rcx, %rax
    addq    %r9, %rax
    movsd   (%rax), %xmm6

    movsd   .Lc0125(%rip), %xmm7

    movsd   %xmm0, %xmm8
    addsd   %xmm8, %xmm8
    movsd   %xmm5, %xmm9
    subsd   %xmm8, %xmm9
    addsd   %xmm6, %xmm9
    mulsd   %xmm7, %xmm9

    movsd   %xmm0, %xmm8
    addsd   %xmm8, %xmm8
    movsd   %xmm3, %xmm10
    subsd   %xmm8, %xmm10
    addsd   %xmm4, %xmm10
    mulsd   %xmm7, %xmm10

    movsd   %xmm0, %xmm8
    addsd   %xmm8, %xmm8
    movsd   %xmm1, %xmm11
    subsd   %xmm8, %xmm11
    addsd   %xmm2, %xmm11
    mulsd   %xmm7, %xmm11

    addsd   %xmm9, %xmm0
    addsd   %xmm10, %xmm0
    addsd   %xmm11, %xmm0

    movsd   %xmm0, 8(%rdi)

.Lpass_kdone:
    addq    $1, -32(%rbp)           # j++
    jmp     .Lpass_j

.Lpass_inext:
    addq    $1, -24(%rbp)           # i++
    jmp     .Lpass_i

.Lpass_done:
    movq    %rbp, %rsp
    popq    %rbp
    ret

    .section .rodata
    .align 8
.Lc0125:
    .quad   0x3fc0000000000000      # 0.125 as double
