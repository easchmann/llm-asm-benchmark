    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

# --------------------------------------------------------------------------
# STENCIL src, dst:
#   for i = 1 .. n-2:
#     for j = 1 .. n-2:
#       dst[i*n+j] = 0.2 * (src[i*n+j] + src[i*n+j-1] + src[i*n+j+1]
#                           + src[(i+1)*n+j] + src[(i-1)*n+j])
#
# Register use inside the macro:
#   r8  = &src[i-1] (north row)
#   r9  = &src[i]   (center row)
#   r10 = &src[i+1] (south row)
#   r11 = &dst[i]   (destination row)
#   rbx = remaining interior rows (n-2)
#   rax = byte offset of j within the row (starts at 8, j = 1)
#   r13 = row stride in bytes (8*n)
#   r14 = vector-loop bound  (n-5)*8
#   r15 = scalar-tail bound  (n-2)*8
#   ymm6/xmm6 = broadcast constant 0.2
# --------------------------------------------------------------------------
.macro STENCIL src, dst
    movq    \src, %r8               # north row  = row 0 (north of i = 1)
    leaq    (\src,%r13), %r9        # center row = row 1
    leaq    (\src,%r13,2), %r10     # south row  = row 2
    leaq    (\dst,%r13), %r11       # dest row   = row 1
    movq    %rbp, %rbx              # rbx = n-2 interior rows

.Lrow\@:
    movq    $8, %rax                # j = 1  ->  byte offset 8

    # ---- vector phase: 4 doubles per iteration ----
.Lvec\@:
    cmpq    %r14, %rax              # while (rax <= (n-5)*8)
    jg      .Ltail\@
    vmovupd (%r9,%rax), %ymm0       # center
    vaddpd  -8(%r9,%rax), %ymm0, %ymm0   # + left
    vaddpd  8(%r9,%rax), %ymm0, %ymm0    # + right
    vaddpd  (%r10,%rax), %ymm0, %ymm0    # + south
    vaddpd  (%r8,%rax), %ymm0, %ymm0     # + north
    vmulpd  %ymm6, %ymm0, %ymm0          # * 0.2
    vmovupd %ymm0, (%r11,%rax)
    addq    $32, %rax
    jmp     .Lvec\@

    # ---- scalar tail: (n-2) mod 4 elements, 0..3 iterations ----
.Ltail\@:
    cmpq    %r15, %rax              # while (rax <= (n-2)*8)
    jg      .Lnext\@
    vmovsd  (%r9,%rax), %xmm0       # center
    vaddsd  -8(%r9,%rax), %xmm0, %xmm0   # + left
    vaddsd  8(%r9,%rax), %xmm0, %xmm0    # + right
    vaddsd  (%r10,%rax), %xmm0, %xmm0    # + south
    vaddsd  (%r8,%rax), %xmm0, %xmm0     # + north
    vmulsd  %xmm6, %xmm0, %xmm0          # * 0.2
    vmovsd  %xmm0, (%r11,%rax)
    addq    $8, %rax
    jmp     .Ltail\@

.Lnext\@:
    addq    %r13, %r8               # advance all four row pointers
    addq    %r13, %r9               # by one row (8*n bytes)
    addq    %r13, %r10
    addq    %r13, %r11
    decq    %rbx
    jnz     .Lrow\@
.endm

# --------------------------------------------------------------------------
# void jacobi2d(long tsteps /* rdi */, long n /* rsi */,
#               double *A /* rdx */, double *B /* rcx */)
# --------------------------------------------------------------------------
jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    leaq    (,%rsi,8), %r13         # r13 = s = 8*n (row stride in bytes)
    leaq    -40(%r13), %r14         # r14 = (n-5)*8  (vector-loop bound)
    leaq    -16(%r13), %r15         # r15 = (n-2)*8  (scalar-tail bound)
    leaq    -2(%rsi), %rbp          # rbp = n-2      (interior row count)
    movq    %rdi, %r12              # r12 = tsteps

    vbroadcastsd .LC0(%rip), %ymm6  # ymm6 = 0.2 in all four lanes

.Ltloop:
    STENCIL %rdx, %rcx              # B = stencil(A)
    STENCIL %rcx, %rdx              # A = stencil(B)
    decq    %r12
    jnz     .Ltloop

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
    .align 8
.LC0:
    .double 0.2
