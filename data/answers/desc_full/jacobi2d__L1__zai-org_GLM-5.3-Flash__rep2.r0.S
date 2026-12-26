# jacobi2d --- 2D Jacobi stencil, AVX (x86-64, SysV, GNU as, AT&T syntax)
#
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps, rsi = n, rdx = A, rcx = B
# A, B: n x n row-major; only interior (1..n-2) updated, borders untouched.
#
# Per timestep: B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j])
#               then     A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j])
#
# Interior columns j = 1 .. n-2.  Vectors of 4 doubles cover j while j <= n-5
# (so j+3 <= n-2); a scalar tail handles the remaining columns.

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

# ----- sweep macro: one full interior sweep, dst <- f(src) --------------------
# \src : pointer to source matrix   \dst : pointer to destination matrix
# Uses: rsi, rdi, rax, rdx, rcx, r12-r15, ymm0; constant in ymm15.
# Row pointers: r12 = &src[i], r13 = &src[i-1], r14 = &src[i+1], r15 = &dst[i]
    .macro  sweep src, dst
    movq    \src, %rsi
    movq    \dst, %rdi
    movq    %rsi, %r13                  # up   = src + 0        (row i-1)
    leaq    (%rsi,%rbx), %r12           # srcRow = src + 8*n    (row i)
    leaq    (%r12,%rbx), %r14           # down  = srcRow + 8*n  (row i+1)
    leaq    (%rdi,%rbx), %r15           # dstRow = dst + 8*n    (row i)
    movq    %r8, %rcx
    subq    $2, %rcx                    # number of interior rows = n-2
.Lrow\@:
    movq    %r8, %rdx
    subq    $5, %rdx                    # last j for full vectors = n-5
    movl    $1, %eax                    # j = 1
.Lvec\@:
    cmpq    %rdx, %rax
    jg      .Ltail\@
    vmovupd (%r12,%rax,8), %ymm0        # A[i][j .. j+3]
    vaddpd  -8(%r12,%rax,8), %ymm0, %ymm0   # + A[i][j-1 ..]
    vaddpd  8(%r12,%rax,8), %ymm0, %ymm0    # + A[i][j+1 ..]
    vaddpd  (%r14,%rax,8), %ymm0, %ymm0     # + A[i+1][j ..]
    vaddpd  (%r13,%rax,8), %ymm0, %ymm0     # + A[i-1][j ..]
    vmulpd  %ymm15, %ymm0, %ymm0            # * 0.2
    vmovupd %ymm0, (%r15,%rax,8)
    addq    $4, %rax
    jmp     .Lvec\@
.Ltail\@:
    movq    %r8, %rdx
    subq    $2, %rdx                    # last interior column j = n-2
.Ltailloop\@:
    cmpq    %rdx, %rax
    jg      .Lrowdone\@
    vmovsd  (%r12,%rax,8), %xmm0        # A[i][j]
    vaddsd  -8(%r12,%rax,8), %xmm0, %xmm0   # + A[i][j-1]
    vaddsd  8(%r12,%rax,8), %xmm0, %xmm0    # + A[i][j+1]
    vaddsd  (%r14,%rax,8), %xmm0, %xmm0     # + A[i+1][j]
    vaddsd  (%r13,%rax,8), %xmm0, %xmm0     # + A[i-1][j]
    vmulsd  %xmm15, %xmm0, %xmm0            # * 0.2
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rax
    jmp     .Ltailloop\@
.Lrowdone\@:
    addq    %rbx, %r12
    addq    %rbx, %r13
    addq    %rbx, %r14
    addq    %rbx, %r15
    decq    %rcx
    jne     .Lrow\@
    .endm

jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                    # keep stack 16-byte aligned

    vbroadcastsd .LC0(%rip), %ymm15     # ymm15 = {0.2, 0.2, 0.2, 0.2}

    movq    %rdi, %r9                   # r9 = tsteps (loop counter)
    movq    %rsi, %r8                   # r8 = n
    leaq    (,%rsi,8), %rbx             # rbx = 8*n = row stride in bytes
    movq    %rdx, %r10                  # r10 = A
    movq    %rcx, %r11                  # r11 = B

.Ltimestep:
    sweep   %r10, %r11                  # pass 1: B <- f(A)
    sweep   %r11, %r10                  # pass 2: A <- f(B)
    decq    %r9
    jne     .Ltimestep

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2
