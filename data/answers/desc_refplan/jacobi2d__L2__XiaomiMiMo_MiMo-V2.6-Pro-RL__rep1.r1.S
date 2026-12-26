#
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# A/B are n x n, row major (element (i,j) at i*n + j).
# One Jacobi step is executed as two half-steps over the interior:
#     B_int = f(A),   A_int = f(B)
# rdx is the matrix read (source), rcx the matrix written (destination);
# the two are swapped after every half-step, so 2*tsteps half-steps run,
# starting with source = A.
#
# Fixed w.r.t. the previous version: the vectorised loop body used to be
# executed before its bound was tested (do-while), so when the vector range
# is empty (n <= 5) one vector iteration still ran, writing past the interior
# and reading out of the array.  The bound is now tested before entering.
#

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %r12

        # half-step counter
        leaq    (%rdi,%rdi), %rdi

        # ymm15 = 0.2 in all 4 lanes
        vbroadcastsd .Lcfifth(%rip), %ymm15

.Lhalf:
        # row pointers for the first interior row i = 1
        movq    %rdx, %rbx                      # source row i-1 (row 0)
        leaq    (%rdx,%rsi,8), %r10             # source row i   (row 1)
        leaq    (%r10,%rsi,8), %r12             # source row i+1 (row 2)
        leaq    (%rcx,%rsi,8), %r11             # destination row i
        movq    $1, %r8                         # i = 1

.Lrow:
        movq    $1, %r9                         # j = 1

        # end of the vector range = 1 + ((n-2) & -4):
        # starts 1, 5, 9, ... and each iteration writes columns j..j+3,
        # so the last column written is at most n-2.
        leaq    -2(%rsi), %rax
        andq    $-4, %rax
        addq    $1, %rax

        cmpq    %rax, %r9                       # nothing to vectorise?
        jae     .Lvecdone

.Lvec:
        # sum = c(i,j) + c(i,j-1) + c(i,j+1) + c(i+1,j) + c(i-1,j)
        vmovupd (%r10,%r9,8),   %ymm0           # centre
        vmovupd -8(%r10,%r9,8), %ymm1           # left
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 8(%r10,%r9,8),  %ymm1           # right
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%r12,%r9,8),   %ymm1           # row i+1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%rbx,%r9,8),   %ymm1           # row i-1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%r9,8)

        addq    $4, %r9
        cmpq    %rax, %r9
        jb      .Lvec

.Lvecdone:
        # scalar tail, stop at n-1 (exclusive), same formula
        leaq    -1(%rsi), %rax

.Lscal:
        cmpq    %rax, %r9
        jae     .Lrowend

        vmovsd  (%r10,%r9,8),   %xmm2           # centre
        vmovsd  -8(%r10,%r9,8), %xmm3           # left
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  8(%r10,%r9,8),  %xmm3           # right
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  (%r12,%r9,8),   %xmm3           # row i+1
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  (%rbx,%r9,8),   %xmm3           # row i-1
        vaddsd  %xmm3, %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2
        vmovsd  %xmm2, (%r11,%r9,8)

        incq    %r9
        jmp     .Lscal

.Lrowend:
        # next interior row while i+1 < n-1
        incq    %r8
        cmpq    %rax, %r8
        jae     .Lhalfend

        leaq    (%rbx,%rsi,8), %rbx
        leaq    (%r10,%rsi,8), %r10
        leaq    (%r12,%rsi,8), %r12
        leaq    (%r11,%rsi,8), %r11
        jmp     .Lrow

.Lhalfend:
        # next half-step: swap source and destination
        xchgq   %rdx, %rcx
        decq    %rdi
        jnz     .Lhalf

        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align  32
.Lcfifth:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
