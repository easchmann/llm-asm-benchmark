/*
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * A, B are n x n matrices stored row-major, element (i,j) at i*n + j.
 *
 * For each of the tsteps iterations:
 *      B[i][j] = 0.2*( A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j] )
 *      A[i][j] = 0.2*( B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j] )
 * for 1 <= i,j <= n-2.  Border rows/columns are never written.
 *
 * Registers used for the whole call:
 *   %r8  = remaining tsteps          %r9  = n
 *   %r10 = A pointer                 %r11 = B pointer
 *   %rbx = row stride in bytes (n*8) %rbp = number of 4-wide vector chunks/row
 *   %r12 = number of leftover scalar elements/row  ((n-2) & 3)
 *   %ymm6 = (0.2, 0.2, 0.2, 0.2);  %xmm6 low lane = 0.2
 *
 * Per row (inside a sweep):
 *   %r13 = src row i-1, %r14 = src row i, %r15 = src row i+1, %rax = dst row i
 *   %rcx = column index j (elements), %rdx = loop counter, %rdi = row counter
 */

    .text

# ----------------------------------------------------------------------
# SWEEP SRC, DST : update interior of DST from SRC
# (local numeric labels keep the double expansion safe)
# ----------------------------------------------------------------------
.macro  SWEEP SRC, DST
    movq    \SRC, %r13              # src row 0  (up row of i = 1)
    leaq    (%r13,%rbx), %r14       # src row 1  (current row)
    leaq    (%r14,%rbx), %r15       # src row 2  (down row)
    leaq    (\DST,%rbx), %rax       # dst row 1
    leaq    -2(%r9), %rdi           # rows to do = n-2

0:                                  # ---- row loop ----
    movq    %rbp, %rdx              # vector chunks left
    movq    $1, %rcx                # j = 1
    testq   %rdx, %rdx
    jz      2f
1:                                  # ---- vector loop (4 doubles) ----
    vmovupd (%r14,%rcx,8), %ymm0            # center  src[i][j .. j+3]
    vmovupd -8(%r14,%rcx,8), %ymm1          # left    src[i][j-1 .. j+2]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r14,%rcx,8), %ymm1           # right   src[i][j+1 .. j+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r13,%rcx,8), %ymm1            # up      src[i-1][j .. j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r15,%rcx,8), %ymm1            # down    src[i+1][j .. j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm6, %ymm0, %ymm0             # * 0.2
    vmovupd %ymm0, (%rax,%rcx,8)            # dst[i][j .. j+3]
    addq    $4, %rcx
    decq    %rdx
    jnz     1b
2:
    movq    %r12, %rdx              # scalar tail count (0..3)
    testq   %rdx, %rdx
    jz      4f
3:                                  # ---- scalar tail ----
    vmovsd  (%r14,%rcx,8), %xmm0            # center
    vaddsd  -8(%r14,%rcx,8), %xmm0, %xmm0   # left
    vaddsd  8(%r14,%rcx,8), %xmm0, %xmm0    # right
    vaddsd  (%r13,%rcx,8), %xmm0, %xmm0     # up
    vaddsd  (%r15,%rcx,8), %xmm0, %xmm0     # down
    vmulsd  %xmm6, %xmm0, %xmm0             # * 0.2
    vmovsd  %xmm0, (%rax,%rcx,8)
    addq    $1, %rcx
    decq    %rdx
    jnz     3b
4:                                  # ---- next row ----
    addq    %rbx, %r13
    addq    %rbx, %r14
    addq    %rbx, %r15
    addq    %rbx, %rax
    decq    %rdi
    jnz     0b
.endm

# ----------------------------------------------------------------------
    .p2align 4
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8               # tsteps
    movq    %rsi, %r9               # n
    movq    %rdx, %r10              # A
    movq    %rcx, %r11              # B

    testq   %r8, %r8
    jle     .Ldone
    cmpq    $3, %r9
    jl      .Ldone

    leaq    (,%r9,8), %rbx          # row stride = n*8
    leaq    -2(%r9), %rax           # m = n-2 interior columns
    movq    %rax, %rbp
    shrq    $2, %rbp                # vector chunks per row = m/4
    andl    $3, %eax                # tail per row = m%4
    movq    %rax, %r12

    vbroadcastsd .LC0(%rip), %ymm6  # 0.2 in all lanes

    .p2align 4
.Ltsteps:
    SWEEP   %r10, %r11              # A -> B
    SWEEP   %r11, %r10              # B -> A
    decq    %r8
    jnz     .Ltsteps

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .p2align 5
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
