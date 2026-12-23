# heat3d.S - x86-64, GNU assembler, AT&T syntax, System V ABI
#
# void heat3d(long tsteps, long n, double *A, double *B)
#
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B
#
# A and B are n x n x n double arrays, last index fastest:
# element (i,j,k) at byte offset 8*((i*n + j)*n + k).
#
# Per time step, two Jacobi sweeps:
#   B(interior) = A + 0.125*(dd_k + dd_j + dd_i)   (sweep 1)
#   A(interior) = same stencil applied to B         (sweep 2)
# where dd_axis = (neighbour on one side) - 2*c + (neighbour on the other).
# Boundary elements are never written.
#
# Register allocation:
#   r15  time-step down-counter          rbx  i counter (n-2 .. 1)
#   r14  8*n  (j stride)                 rbp  j counter (n-2 .. 1)
#   r13  8*n*n (i stride)                r12  pi: &src(i,1,1)
#   r9   ((n-2)&~3)*8 vector row span    r11  pj: &src(i,j,1)
#   r10  (n-2)*8    full row span        rax  p: running src pointer
#   r8   dst-src byte delta (store at [p+r8])
#   rsi  inner-loop end pointer
#   rdi  scratch inside the k loop (n-2 itself lives at (%rsp))
#   ymm7 0.125 in all lanes; ymm0..6,ymm8 working registers
#
# Only SSE2/AVX encodings used (VEX throughout, no AVX-512, no FMA).

    .text

# ---------------------------------------------------------------------------
# One full sweep: dst = stencil(src), interior only.
# Uses a marching-pointer structure; dst address = src address + r8.
# ---------------------------------------------------------------------------
.macro SWEEP src, dst
    movq    \dst, %r8
    subq    \src, %r8                # r8 = dst - src (byte delta)
    leaq    8(\src,%r14,1), %r12     # pi = src + 8n + 8
    addq    %r13, %r12               #      + 8n*n  -> element (1,1,1)
    movq    (%rsp), %rbx             # i counter = n-2
1:                                   # -------- i loop (i = 1 .. n-2)
    movq    (%rsp), %rbp             # j counter = n-2
    movq    %r12, %r11               # pj = pi
2:                                   # -------- j loop (j = 1 .. n-2)
    movq    %r11, %rax               # p  = &src(i,j,1)
    leaq    (%r11,%r9,1), %rsi       # end of vector part of the row
    cmpq    %rsi, %rax
    jae     4f                       # fewer than 4 interior elements
3:                                   # -------- vector k loop: 4 doubles
    vmovupd (%rax), %ymm0            # c
    vmovupd -8(%rax), %ymm1          # (i,j,k-1)
    vmovupd 8(%rax), %ymm2           # (i,j,k+1)
    movq    %rax, %rdi
    subq    %r14, %rdi
    vmovupd (%rdi), %ymm3            # (i,j-1,k)
    vmovupd (%rax,%r14,1), %ymm4     # (i,j+1,k)
    movq    %rax, %rdi
    subq    %r13, %rdi
    vmovupd (%rdi), %ymm5            # (i-1,j,k)
    vmovupd (%rax,%r13,1), %ymm6     # (i+1,j,k)
    vaddpd  %ymm0, %ymm0, %ymm8      # 2*c
    vsubpd  %ymm8, %ymm1, %ymm1      # (k-1) - 2c
    vaddpd  %ymm2, %ymm1, %ymm1      #   + (k+1)   = dd_k
    vsubpd  %ymm8, %ymm3, %ymm3      # (j-1) - 2c
    vaddpd  %ymm4, %ymm3, %ymm3      #   + (j+1)   = dd_j
    vsubpd  %ymm8, %ymm5, %ymm5      # (i-1) - 2c
    vaddpd  %ymm6, %ymm5, %ymm5      #   + (i+1)   = dd_i
    vaddpd  %ymm3, %ymm1, %ymm1      # dd_k + dd_j
    vaddpd  %ymm5, %ymm1, %ymm1      #        + dd_i
    vmulpd  %ymm7, %ymm1, %ymm1      # 0.125 * (...)
    vaddpd  %ymm1, %ymm0, %ymm0      # c + 0.125*(...)
    vmovupd %ymm0, (%rax,%r8,1)      # dst(i,j,k..k+3)
    addq    $32, %rax
    cmpq    %rsi, %rax
    jb      3b
4:
    leaq    (%r11,%r10,1), %rsi      # end of whole interior row
    cmpq    %rsi, %rax
    jae     6f                       # no scalar remainder
5:                                   # -------- scalar k loop: 0..3 doubles
    vmovsd  (%rax), %xmm0
    vmovsd  -8(%rax), %xmm1
    vmovsd  8(%rax), %xmm2
    movq    %rax, %rdi
    subq    %r14, %rdi
    vmovsd  (%rdi), %xmm3
    vmovsd  (%rax,%r14,1), %xmm4
    movq    %rax, %rdi
    subq    %r13, %rdi
    vmovsd  (%rdi), %xmm5
    vmovsd  (%rax,%r13,1), %xmm6
    vaddsd  %xmm0, %xmm0, %xmm8
    vsubsd  %xmm8, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vsubsd  %xmm8, %xmm3, %xmm3
    vaddsd  %xmm4, %xmm3, %xmm3
    vsubsd  %xmm8, %xmm5, %xmm5
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%r8,1)
    addq    $8, %rax
    cmpq    %rsi, %rax
    jb      5b
6:
    addq    %r14, %r11               # next j row
    subq    $1, %rbp
    jne     2b
    addq    %r13, %r12               # next i plane
    subq    $1, %rbx
    jne     1b
.endm

    .p2align 4
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15               # tsteps -> r15
    leaq    -2(%rsi), %rdi           # n-2
    pushq   %rdi                     # (%rsp) = counter reload value

    movq    %rsi, %rax
    imulq   %rsi, %rax               # n*n
    leaq    (,%rsi,8), %r14          # r14 = 8*n    (j stride)
    leaq    (,%rax,8), %r13          # r13 = 8*n*n  (i stride)

    movq    %rdi, %r9
    andq    $-4, %r9                 # (n-2) rounded down to multiple of 4
    shlq    $3, %r9                  # r9  = ((n-2)&~3)*8
    movq    %rdi, %r10
    shlq    $3, %r10                 # r10 = (n-2)*8

    vbroadcastsd .LC0(%rip), %ymm7   # 0.125 in all four lanes

.Ltimeloop:
    SWEEP   %rdx, %rcx               # sweep 1: B = stencil(A)
    SWEEP   %rcx, %rdx               # sweep 2: A = stencil(B)
    subq    $1, %r15
    jne     .Ltimeloop

    vzeroupper

    addq    $8, %rsp                 # drop saved (n-2)
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.LC0:
    .quad   0x3FC0000000000000       # 0.125 (exact power of two)
