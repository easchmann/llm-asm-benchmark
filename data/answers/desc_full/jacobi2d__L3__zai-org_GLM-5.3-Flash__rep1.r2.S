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
# Uses AVX/AVX2, no calls, no AVX-512.
#
# Register roles inside the function:
#   rbx = n
#   r14 = source matrix base (current sweep)
#   r15 = destination matrix base (current sweep)
#   ymm5 = 0.2 broadcast to all lanes
#   r12 = spare copy of A base (not strictly needed, kept for clarity)
# -----------------------------------------------------------------------------
    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
    .p2align 4

# ---------------------------------------------------------------------------
# Macro: one full pass over the interior of a matrix pair.
#   rbx = n, r14 = source base, r15 = destination base,
#   ymm5 = broadcast 0.2 (must not be clobbered by the macro).
# Scratch: rax (j), rcx (n-1), rdx (n-5), rsi (dst row), r8 (i),
#          r9 (up row), r10 (middle row), r11 (down row), ymm0.
# ---------------------------------------------------------------------------
.macro PHASE
    movq    %r14, %r9                   # rowUp   = src + (i-1)*stride
    leaq    (%r9,%rbx,8), %r10          # rowMid  = rowUp + n*8
    leaq    (%r10,%rbx,8), %r11         # rowDn   = rowMid + n*8
    leaq    (%r15,%rbx,8), %rsi         # dstRow  = dst + i*n*8

    leaq    -1(%rbx), %rcx              # rcx = n - 1  (row/tail limit)
    movq    %rbx, %rdx
    subq    $5, %rdx                    # rdx = n - 5  (vector loop limit)

    movq    $1, %r8                     # i = 1
91:
    movq    $1, %rax                    # j = 1
92:
    cmpq    %rdx, %rax                  # vector part: j <= n-5 (j..j+3 interior)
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
    movq    %rdx, %r14                  # r14 = source base (starts as A)
    movq    %rcx, %r15                  # r15 = destination base (starts as B)
                                        # rdi = tsteps (loop counter)

    # Load 0.2 into all lanes.
    vbroadcastsd .Lc02(%rip), %ymm5     # ymm5 = 0.2 in all lanes

.Ltime_loop:
    PHASE                               # pass 1: A -> B
    xchgq   %r14, %r15                  # swap source/destination roles
    PHASE                               # pass 2: B -> A
    xchgq   %r14, %r15                  # restore for next timestep

    decq    %rdi
    jnz     .Ltime_loop

    vzeroupper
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
