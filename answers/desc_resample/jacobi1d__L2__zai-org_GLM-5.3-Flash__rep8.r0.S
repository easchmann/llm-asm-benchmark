# ---------------------------------------------------------------------------
# jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V AMD64, GNU assembler (AT&T syntax).
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# For each time step:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for 1 <= i <= n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for 1 <= i <= n-2
# Boundary elements A[0], A[n-1], B[0], B[n-1] are never written.
#
# Each sweep is vectorized 2 doubles at a time (SSE2 movupd/addpd/divpd):
#   v0 = A[i-1], A[i]
#   v1 = A[i],   A[i+1]
#   v2 = A[i+1], A[i+2]
#   sum lanes: (A[i-1]+A[i]+A[i+1], A[i]+A[i+1]+A[i+2])
# A scalar (movsd) tail loop handles the possible odd leftover element.
# Division by 3.0 is done with divpd/divsd so results match the C
# semantics (left-to-right sum, then a correctly rounded divide).
# ---------------------------------------------------------------------------

    .text
    .globl  jacobi1d
    .p2align 4
jacobi1d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %rbx              # rbx = tsteps
    movq    %rsi, %r14
    shlq    $3, %r14                # r14 = 8*n  (array size in bytes)
    movq    %rdx, %r12              # r12 = A
    movq    %rcx, %r13              # r13 = B

    movupd  .LCd3(%rip), %xmm3      # xmm3 = (3.0, 3.0)

.Ltime_loop:
    # ---------------- sweep 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 ----------------
    leaq    -16(%r12,%r14), %r10    # r10 = &A[n-2]   (last interior element)
    leaq    8(%r12), %rax           # rax = &A[1]     (source cursor p)
    leaq    8(%r13), %r11           # r11 = &B[1]     (dest cursor q)
.Lvec0:
    cmpq    %r10, %rax
    jae     .Lscl0                  # pair needs i+1 <= n-2  =>  p < limit
    movupd  -8(%rax), %xmm0         # (A[i-1], A[i])
    movupd  (%rax), %xmm1           # (A[i],   A[i+1])
    movupd  8(%rax), %xmm2          # (A[i+1], A[i+2])
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    divpd   %xmm3, %xmm0
    movupd  %xmm0, (%r11)
    addq    $16, %rax
    addq    $16, %r11
    jmp     .Lvec0
.Lscl0:
    cmpq    %r10, %rax
    ja      .Lend0                  # p > limit -> sweep finished
    movsd   -8(%rax), %xmm0         # A[i-1]
    addsd   (%rax), %xmm0           # + A[i]
    addsd   8(%rax), %xmm0          # + A[i+1]
    divsd   %xmm3, %xmm0
    movsd   %xmm0, (%r11)
    addq    $8, %rax
    addq    $8, %r11
    jmp     .Lscl0
.Lend0:

    # ---------------- sweep 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 ----------------
    leaq    -16(%r13,%r14), %r10    # r10 = &B[n-2]
    leaq    8(%r13), %rax           # rax = &B[1]
    leaq    8(%r12), %r11           # r11 = &A[1]
.Lvec1:
    cmpq    %r10, %rax
    jae     .Lscl1
    movupd  -8(%rax), %xmm0         # (B[i-1], B[i])
    movupd  (%rax), %xmm1           # (B[i],   B[i+1])
    movupd  8(%rax), %xmm2          # (B[i+1], B[i+2])
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    divpd   %xmm3, %xmm0
    movupd  %xmm0, (%r11)
    addq    $16, %rax
    addq    $16, %r11
    jmp     .Lvec1
.Lscl1:
    cmpq    %r10, %rax
    ja      .Lend1
    movsd   -8(%rax), %xmm0         # B[i-1]
    addsd   (%rax), %xmm0           # + B[i]
    addsd   8(%rax), %xmm0          # + B[i+1]
    divsd   %xmm3, %xmm0
    movsd   %xmm0, (%r11)
    addq    $8, %rax
    addq    $8, %r11
    jmp     .Lscl1
.Lend1:

    decq    %rbx
    jne     .Ltime_loop

    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
    .align 16
.LCd3:
    .quad 0x4008000000000000        # 3.0
    .quad 0x4008000000000000        # 3.0
