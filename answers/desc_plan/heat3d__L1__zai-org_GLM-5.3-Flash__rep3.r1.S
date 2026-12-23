# void heat3d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 SysV.
#
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# The update
#   c + 0.125*(n1-2c) + 0.125*(n2-2c) + 0.125*(n3-2c)
# equals 0.125*(sum of the 6 neighbors) + 0.25*c  (both 0.125 and 0.25 exact
# powers of two, so this is mathematically the same result).
#
# One "half-step" computes dst from src for all interior points; we do
# 2*tsteps half-steps, swapping src/dst at the bottom of each one, so A and B
# alternate source/destination exactly as required.
#
# Register plan:
#   rbx = src row (i-1, j)   r12 = src row (i, j-1)
#   rbp = src row (i+1, j)   r13 = src row (i, j)     r14 = src row (i, j+1)
#   r15 = dst row (i, j)
#   rsi = src base, rdi = dst base (swapped with xchg each half-step)
#   r8  = 8*n (row stride), r9 = 8*n*n (plane stride; borrowed as vector
#         counter inside rows, reloaded from the stack at plane transitions)
#   r10 = 2*tsteps, rax = byte offset of k, rcx = j counter,
#   rdx = i counter, r11 = scalar-tail counter
#   ymm4 = 0.25 broadcast, ymm5 = 0.125 broadcast (both caller-saved regs,
#   so the callee-saved ymm8..ymm15 are never touched)
#
# All six row pointers advance by r8 (one row) at the end of every j
# iteration.  After the m = n-2 j iterations the pointer fixup to enter
# the next plane is then a uniform "+2 doubles = +16 bytes" for all six:
#   rbx: row(i-1,n-1)+2 = row(i,1)      rbp: row(i+1,n-1)+2 = row(i+2,1)
#   r12: row(i,n-2)+2   = row(i+1,0)    r13: row(i,n-1)+2   = row(i+1,1)
#   r14: row(i,n)+2     = row(i+1,2)    r15: dst row(i,n-1)+2 = dst row(i+1,1)
# (On the very last plane these values are formed but never dereferenced.)

.text
.globl heat3d
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    # ---------------- setup ----------------
    movq    %rsi, %r8
    shlq    $3, %r8                 # r8 = 8*n (row stride in bytes)
    movq    %r8, %r9
    imulq   %rsi, %r9               # r9 = 8*n*n (plane stride in bytes)
    movq    %rdi, %r10
    addq    %r10, %r10              # r10 = 2*tsteps half-steps
    movq    %rdx, %r11              # remember A (rsi still holds n here)
    movq    %rsi, %rax
    subq    $2, %rax                # m = n-2
    cmpq    $0, %rax
    jle     .Lepilogue              # defensive: n <= 2 -> nothing to do
    testq   %r10, %r10
    jle     .Lepilogue              # defensive: tsteps <= 0 -> nothing to do
    movq    %rax, (%rsp)            # save m
    movq    %r9, 24(%rsp)           # save 8*n*n
    movq    %rax, %rdx
    shrq    $2, %rdx
    andq    $3, %rax
    movq    %rdx, 8(%rsp)           # V = m >> 2  (4-wide vectors per row)
    movq    %rax, 16(%rsp)          # t = m & 3   (scalar tail count)
    movq    %r11, %rsi              # src base = A
    movq    %rcx, %rdi              # dst base = B

    vbroadcastsd .Lc25(%rip), %ymm4     # 0.25 in every lane
    vbroadcastsd .Lc125(%rip), %ymm5    # 0.125 in every lane

# ================= half-step loop =================
.Lhalf:
    # Initial pointers (row (a,b) starts at element a*n+b):
    leaq    8(%rsi), %rbx           # src row (i-1,j) starts at (0,1)
    leaq    8(%rsi,%r8,2), %rbp     # src row (i+1,j) starts at (2,1)
    leaq    (%rsi,%r8), %r12        # src row (i,j-1) starts at (1,0)
    leaq    8(%rsi,%r8), %r13       # src row (i,j)   starts at (1,1)
    leaq    16(%rsi,%r8), %r14      # src row (i,j+1) starts at (1,2)
    leaq    8(%rdi,%r8), %r15       # dst row (1,1)
    movq    (%rsp), %rdx            # i counter = m planes

    # ---------------- plane loop (i = 1 .. n-2) ----------------
.Li_loop:
    movq    (%rsp), %rcx            # j counter = m rows

    # ---------------- row loop (j = 1 .. n-2) ----------------
.Lj_loop:
    movq    $8, %rax                # rax = 8*k, first interior k = 1
    movq    8(%rsp), %r9            # r9 = V (vector count)
    movq    16(%rsp), %r11          # r11 = t (scalar tail count)

    testq   %r9, %r9
    jz      .Ltail

.Lvec_loop:
    vmovupd (%r13,%rax), %ymm0          # center
    vmovupd -8(%r13,%rax), %ymm1        # k-1
    vaddpd  8(%r13,%rax), %ymm1, %ymm1  # + k+1
    vaddpd  (%r12,%rax), %ymm1, %ymm1   # + j-1
    vaddpd  (%r14,%rax), %ymm1, %ymm1   # + j+1
    vaddpd  (%rbx,%rax), %ymm1, %ymm1   # + i-1
    vaddpd  (%rbp,%rax), %ymm1, %ymm1   # + i+1
    vmulpd  %ymm4, %ymm0, %ymm0         # center * 0.25
    vmulpd  %ymm5, %ymm1, %ymm1         # neighbors * 0.125
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%rax)
    addq    $32, %rax
    decq    %r9
    jnz     .Lvec_loop

.Ltail:
    testq   %r11, %r11
    jz      .Lrowdone

.Ltail_loop:
    movsd   (%r13,%rax), %xmm0          # center
    movsd   -8(%r13,%rax), %xmm1        # k-1
    addsd   8(%r13,%rax), %xmm1         # + k+1
    addsd   (%r12,%rax), %xmm1          # + j-1
    addsd   (%r14,%rax), %xmm1          # + j+1
    addsd   (%rbx,%rax), %xmm1          # + i-1
    addsd   (%rbp,%rax), %xmm1          # + i+1
    mulsd   %xmm4, %xmm0                # center * 0.25
    mulsd   %xmm5, %xmm1                # neighbors * 0.125
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r15,%rax)
    addq    $8, %rax
    decq    %r11
    jnz     .Ltail_loop

.Lrowdone:
    # advance all six row pointers to the next j (rbx/rbp must move too,
    # since rows (i-1,j) and (i+1,j) depend on j just like the others)
    addq    %r8, %rbx
    addq    %r8, %rbp
    addq    %r8, %r12
    addq    %r8, %r13
    addq    %r8, %r14
    addq    %r8, %r15
    decq    %rcx
    jnz     .Lj_loop

    # after the m increments (with every pointer having moved m rows):
    #   rbx = row(i-1, n-1)   rbp = row(i+1, n-1)
    #   r12 = row(i, n-2)     r13 = row(i, n-1)
    #   r14 = row(i, n)       r15 = dst row(i, n-1)
    # Entering plane i+1, every pointer is off by exactly +2 doubles:
    #   rbx -> row(i,1)      rbp -> row(i+2,1)
    #   r12 -> row(i+1,0)    r13 -> row(i+1,1)
    #   r14 -> row(i+1,2)    r15 -> dst row(i+1,1)
    # (On the very last pass these values are never dereferenced.)
    movq    24(%rsp), %r9           # restore r9 = 8*n*n
    addq    $16, %rbx
    addq    $16, %rbp
    addq    $16, %r12
    addq    $16, %r13
    addq    $16, %r14
    addq    $16, %r15
    decq    %rdx
    jnz     .Li_loop

    # swap source/destination for the next half-step
    xchgq   %rsi, %rdi
    decq    %r10
    jnz     .Lhalf

.Lepilogue:
    vzeroupper
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
.align 8
.Lc25:                                  # 0.25
    .quad 0x3FD0000000000000
.Lc125:                                 # 0.125
    .quad 0x3FC0000000000000
