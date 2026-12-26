# jacobi2d.S — GNU assembler, AT&T syntax, x86-64 System V
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Two symmetric sweeps per time step (A->B, then B->A).  The sweep body is
# written once as a local (internal, leaf) subroutine invoked with call/ret —
# it touches no external symbols and preserves every callee-saved register.
#
# Fix vs. previous version: the row pointers for the "up" and "down" source
# rows are recomputed at the start of every row from the center/dst pointers
# (which advance by one row stride per iteration).  The old version advanced
# all four pointers by rbx after each row, which desynchronized the up/down
# pointers (they ended up at column m+1 of the *previous* role row instead of
# column 1 of the correct row), corrupting results and writing out of bounds.

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

# Register map:
#   rbx  = row stride in bytes = 8*n          (callee-saved, pushed)
#   rbp  = q = 4-double vector chunks per row = (n-2) >> 2  (pushed)
#   r12  = A base                             (pushed)
#   r13  = B base                             (pushed)
#   r14  = r = scalar tail count = (n-2) & 3  (pushed)
#   rdi  = time-step countdown
#   r8   = m = n - 2 (interior rows/columns per sweep)
# Per sweep (.Lsweep receives SRC base in rax, DST base in r11):
#   r9   = src row i-1, column 1   (recomputed each row)
#   r10  = src row i,   column 1   (advances by rbx per row)
#   r11  = src row i+1, column 1   (recomputed each row)
#   rsi  = dst row i,   column 1   (advances by rbx per row)
#   rcx  = row counter, rax = chunk counter, rdx = tail counter
# Vector regs: ymm0..ymm4 = stencil loads, ymm5 = accumulator,
#              ymm6 = broadcast 0.2 (low xmm lane doubles as scalar 0.2)

jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    subq    $8, %rsp                # keep stack 16-byte aligned

    movq    %rsi, %rbx
    shlq    $3, %rbx                # rbx = 8*n (row stride in bytes)
    leaq    -2(%rsi), %r8           # r8 = m = n - 2 (>= 1 since n >= 3)
    movq    %r8, %rbp
    shrq    $2, %rbp                # rbp = q = m >> 2   (may be 0)
    movq    %r8, %r14
    andq    $3, %r14                # r14 = r = m & 3    (may be 0)
    movq    %rdx, %r12              # r12 = A
    movq    %rcx, %r13              # r13 = B

    vbroadcastsd .LC02(%rip), %ymm6 # ymm6/xmm6 = 0.2 (loaded once)

.Ltloop:                                # time loop, tsteps >= 1 guaranteed
    movq    %r12, %rax
    movq    %r13, %r11
    call    .Lsweep                 # sweep 1: B interior = 0.2*stencil(A)
    movq    %r13, %rax
    movq    %r12, %r11
    call    .Lsweep                 # sweep 2: A interior = 0.2*stencil(B)
    decq    %rdi
    jnz     .Ltloop

    vzeroupper
    addq    $8, %rsp
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# .Lsweep: dst[i][j] = 0.2 * (src[i][j] + src[i][j-1] + src[i][j+1]
#                             + src[i-1][j] + src[i+1][j])
# for i = 1..n-2, j = 1..n-2.  rax = SRC base, r11 = DST base on entry.
# Clobbers only caller-saved registers (rax, rcx, rdx, rsi, r9, r10, r11, ymm).
.Lsweep:
    movq    %r11, %rsi
    leaq    8(%rsi,%rbx), %rsi      # rsi = dst[1][1]
    leaq    8(%rax,%rbx), %r10      # r10 = src[1][1]
    movq    %r8, %rcx               # exactly m = n-2 rows

.Lrow:
    movq    %r10, %r9
    subq    %rbx, %r9               # r9  = src row i-1, column 1
    leaq    (%r10,%rbx), %r11       # r11 = src row i+1, column 1
                                    # (r10 = src row i, column 1 already)

    # ---- vectorized part: q chunks of 4 columns (zero-iteration safe) ----
    movq    %rbp, %rax
    testq   %rax, %rax
    jz      .Ltail
.Lvec:
    vmovupd (%r10), %ymm0           # center (columns c..c+3)
    vmovupd -8(%r10), %ymm1         # left neighbor (columns c-1..c+2)
    vmovupd 8(%r10), %ymm2          # right neighbor (columns c+1..c+4)
    vmovupd (%r9), %ymm3            # row above
    vmovupd (%r11), %ymm4           # row below
    vaddpd  %ymm1, %ymm0, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm5, %ymm5     # * 0.2
    vmovupd %ymm5, (%rsi)
    addq    $32, %r9
    addq    $32, %r10
    addq    $32, %r11
    addq    $32, %rsi
    decq    %rax
    jnz     .Lvec

.Ltail:
    # ---- scalar tail: r remaining columns (zero-iteration safe) ----
    movq    %r14, %rdx
    testq   %rdx, %rdx
    jz      .Lnextrow
.Lscalar:
    vmovsd  (%r10), %xmm1           # center
    vmovsd  -8(%r10), %xmm0         # left neighbor
    vmovsd  8(%r10), %xmm2          # right neighbor
    vmovsd  (%r9), %xmm3            # row above
    vmovsd  (%r11), %xmm4           # row below
    vaddsd  %xmm1, %xmm0, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmulsd  %xmm6, %xmm5, %xmm5     # * 0.2
    vmovsd  %xmm5, (%rsi)
    addq    $8, %r9
    addq    $8, %r10
    addq    $8, %r11
    addq    $8, %rsi
    decq    %rdx
    jnz     .Lscalar

.Lnextrow:
    addq    %rbx, %r10              # advance center source pointer one row
    addq    %rbx, %rsi              # advance destination pointer one row
    decq    %rcx
    jnz     .Lrow                   # up/down pointers recomputed next row
    ret

    .size   jacobi2d, . - jacobi2d

    .align  8
.LC02:
    .double 0.2
