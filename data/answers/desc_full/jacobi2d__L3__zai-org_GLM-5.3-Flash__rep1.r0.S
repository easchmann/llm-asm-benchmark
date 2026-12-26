# -----------------------------------------------------------------------------
# jacobi2d.S
#
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# One sweep replaces interior elements of the destination matrix with
#   0.2 * (center + left + right + up + down)
# Sweeps go A -> B, then B -> A, repeated tsteps times.
# Borders are left untouched.
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
# Uses AVX (128/256-bit FP), no calls, no AVX-512.
# -----------------------------------------------------------------------------
    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
    .p2align 4

# ---------------------------------------------------------------------------
# Macro: one full pass over the interior of a matrix pair.
#   rbx = n, r12 = source base, r13 = destination base, rdi = tsteps (clobber
#   not touched here), ymm5 = broadcast 0.2.
# Scratch inside: rax (j), rcx (n-1), rdx (n-5), rsi, r8 (i), r9..r11 (rows),
#                 r14 (src), r15 (dst).
# ---------------------------------------------------------------------------
.macro PHASE
    movq    %r12, %r14                  # r14 = src base
    movq    %r13, %r15                  # r15 = dst base

    leaq    -1(%rbx), %rcx              # rcx = n - 1  (row-loop / tail limit)
    movq    %rbx, %rdx
    subq    $5, %rdx                    # rdx = n - 5  (vector loop limit)

    movq    $1, %r8                     # i = 1
    movq    %r14, %r9                   # rowUp   = src + (i-1)*stride
    leaq    (%r9,%rbx,8), %r10          # rowMid  = rowUp + n*8
    leaq    (%r10,%rbx,8), %r11         # rowDn   = rowMid + n*8
    leaq    (%r15,%rbx,8), %rsi         # dstRow  = dst + i*n*8

91:
    movq    $1, %rax                    # j = 1
92:
    cmpq    %rdx, %rax                  # vector part: j <= n-5 (j..j+3 within interior)
    jg      93f
    vmovupd (%r9,%rax,8), %ymm0         # up
    vaddpd  (%r11,%rax,8), %ymm0, %ymm0 # + down
    vaddpd  -8(%r10,%rax,8), %ymm0, %ymm0   # + left
    vaddpd  8(%r10,%rax,8), %ymm0, %ymm0    # + right
    vaddpd  (%r10,%rax,8), %ymm0, %ymm0     # + center
    vmulpd  %ymm5, %ymm0, %ymm0         # * 0.2
    vmovupd %ymm0, (%rsi,%rax,8)
    addq    $4, %rax
    jmp     92b
93:
    cmpq    %rcx, %rax                  # scalar tail: j <= n-2
    jge     95f
    vmovsd  (%r9,%rax,8), %xmm0         # up
    vaddsd  (%r11,%rax,8), %xmm0, %xmm0 # + down
    vaddsd  -8(%r10,%rax,8), %xmm0, %xmm0   # + left
    vaddsd  8(%r10,%rax,8), %xmm0, %xmm0    # + right
    vaddsd  (%r10,%rax,8), %xmm0, %xmm0     # + center
    vmulsd  %xmm5, %xmm0, %xmm0         # * 0.2
    vmovsd  %xmm0, (%rsi,%rax,8)
    incq    %rax
    jmp     93b
95:
    incq    %r8                         # next row
    leaq    (%r9,%rbx,8), %r9
    leaq    (%r10,%rbx,8), %r10
    leaq    (%r11,%rbx,8), %r11
    leaq    (%rsi,%rbx,8), %rsi
    cmpq    %rcx, %r8                   # continue while i < n-1  (i.e. i <= n-2)
    jb      91b
.endm

# ---------------------------------------------------------------------------
# jacobi2d(tsteps=rdi, n=rsi, A=rdx, B=rcx)
# ---------------------------------------------------------------------------
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %rbx                  # rbx = n
    movq    %rdx, %r12                  # r12 = A
    movq    %rcx, %r13                  # r13 = B
                                        # rdi = tsteps (loop counter)

    vmovddup .Lc02(%rip), %ymm5         # ymm5 = 0.2 in all lanes

.Ltime_loop:
    PHASE                               # pass 1: A -> B
    xchgq   %r12, %r13                  # swap roles
    PHASE                               # pass 2: B -> A
    xchgq   %r12, %r13                  # restore for next timestep

    decq    %rdi
    jnz     .Ltime_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   jacobi2d, . - jacobi2d

    .section .rodata
    .p2align 3
.Lc02:
    .double 0.2
