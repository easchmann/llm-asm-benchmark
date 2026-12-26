    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

/*
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 *   rdi = tsteps,  rsi = n,  rdx = A,  rcx = B
 *
 * Per time step, for all 1 <= i,j <= n-2:
 *   B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1]
 *                    + A[i-1][j] + A[i+1][j]);
 * then the same from B back into A.
 */

/*
 * One full sweep: dst[i][j] = 0.2 * (src[i][j] + src[i][j-1]
 *   + src[i][j+1] + src[i-1][j] + src[i+1][j]) for interior points.
 *
 * Register use (set up by caller, not modified):
 *   r8  = row stride in bytes (8*n)
 *   r9  = number of full 4-double vector chunks per row ((n-2) >> 2)
 *   r10 = remaining scalar elements per row      ((n-2) & 3)
 *   rsi = n
 *   ymm5 = 0.2 in all four lanes
 * Scratch:
 *   r14 = &src[i][1], r13 = &src[i-1][1], r12 = &src[i+1][1]
 *   r15 = &dst[i][1]
 *   r11 = interior rows remaining, rax = column byte offset,
 *   rbx = chunk counter
 */
.macro SWEEP src, dst
    leaq    8(%\src,%r8), %r14          # &src[1][1]
    leaq    8(%\dst,%r8), %r15          # &dst[1][1]
    movq    %r14, %r13
    subq    %r8, %r13                   # &src[0][1] (row above)
    leaq    (%r14,%r8), %r12            # &src[2][1] (row below)
    leaq    -2(%rsi), %r11              # interior row count = n-2
.Lrows\@:
    xorl    %eax, %eax                  # byte offset from column 1
    movq    %r9, %rbx
    testq   %rbx, %rbx
    je      .Ltail\@
.Lvec\@:
    vmovupd (%r14,%rax), %ymm0          # src[i][j]
    vmovupd -8(%r14,%rax), %ymm1        # src[i][j-1]
    vmovupd 8(%r14,%rax), %ymm2         # src[i][j+1]
    vmovupd (%r13,%rax), %ymm3          # src[i-1][j]
    vmovupd (%r12,%rax), %ymm4          # src[i+1][j]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%rax)          # dst[i][j]
    addq    $32, %rax
    decq    %rbx
    jne     .Lvec\@
.Ltail\@:
    movq    %r10, %rbx
    testq   %rbx, %rbx
    je      .Lnext\@
.Lscalar\@:
    vmovsd  (%r14,%rax), %xmm0          # src[i][j]
    vmovsd  -8(%r14,%rax), %xmm1        # src[i][j-1]
    vmovsd  8(%r14,%rax), %xmm2         # src[i][j+1]
    vmovsd  (%r13,%rax), %xmm3          # src[i-1][j]
    vmovsd  (%r12,%rax), %xmm4          # src[i+1][j]
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax)          # dst[i][j]
    addq    $8, %rax
    decq    %rbx
    jne     .Lscalar\@
.Lnext\@:
    addq    %r8, %r14                   # advance all row pointers
    addq    %r8, %r15
    addq    %r8, %r13
    addq    %r8, %r12
    decq    %r11
    jne     .Lrows\@
.endm

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    leaq    (,%rsi,8), %r8              # row stride in bytes
    leaq    -2(%rsi), %r9
    movq    %r9, %r10
    andq    $3, %r10                    # tail count = (n-2) & 3
    shrq    $2, %r9                     # vector chunks = (n-2) >> 2

    vbroadcastsd .LC02(%rip), %ymm5     # 0.2 in every lane

    testq   %rdi, %rdi
    je      .Ldone
.Ltimestep:
    SWEEP   rdx, rcx                    # B <- stencil(A)
    SWEEP   rcx, rdx                    # A <- stencil(B)
    decq    %rdi
    jne     .Ltimestep
.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC02:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
