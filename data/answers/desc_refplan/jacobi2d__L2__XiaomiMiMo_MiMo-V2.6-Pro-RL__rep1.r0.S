#
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# One "step" of the Jacobi stencil is split into two half-steps:
#   B_int = f(A),  A_int = f(B)
# During a half-step the matrix read is the source and the matrix written is
# the destination; the roles are swapped after every half-step, so that
# 2*tsteps half-steps are executed in total, starting with source = A.
#

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %r12

        # rdi = number of half-steps = 2 * tsteps
        leaq    (%rdi,%rdi), %rdi

        # ymm15 = 0.2 in every lane (constant kept in .rodata)
        vbroadcastsd .Lcfifth(%rip), %ymm15

.Lhalf:
        # Row pointers for the first interior row i = 1:
        #   rbx  = source row i-1 (= 0)
        #   r10  = source row i   (= 1)
        #   r12  = source row i+1 (= 2)
        #   r11  = destination row i (= 1)
        movq    %rdx, %rbx
        leaq    (%rdx,%rsi,8), %r10
        leaq    (%r10,%rsi,8), %r12
        leaq    (%rcx,%rsi,8), %r11
        movq    $1, %r8

.Lrow:
        # r9 = first column of the row (j = 1)
        movq    $1, %r9

        # rax = 1 + ((n - 2) & -4): one past the last vectorised start column.
        # The vector loop covers columns 1 .. ((n-2) & -4) in groups of 4.
        leaq    -2(%rsi), %rax
        andq    $-4, %rax
        addq    $1, %rax

.Lvec:
        # sum = c(i,j) + c(i,j-1) + c(i,j+1) + c(i+1,j) + c(i-1,j)
        vmovupd (%r10,%r9,8),   %ymm0          # centre
        vmovupd -8(%r10,%r9,8), %ymm1          # left
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 8(%r10,%r9,8),  %ymm1          # right
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%r12,%r9,8),   %ymm1          # row i+1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%rbx,%r9,8),   %ymm1          # row i-1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0           # * 0.2
        vmovupd %ymm0, (%r11,%r9,8)
        addq    $4, %r9
        cmpq    %rax, %r9
        jb      .Lvec

        # Scalar tail for the remaining interior columns j .. n-2
        leaq    -1(%rsi), %rax                 # rax = n - 1
.Lscal:
        cmpq    %rax, %r9
        jae     .Lrowend

        vmovsd  (%r10,%r9,8),   %xmm2          # centre
        vmovsd  -8(%r10,%r9,8), %xmm3          # left
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  8(%r10,%r9,8),  %xmm3          # right
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  (%r12,%r9,8),   %xmm3          # row i+1
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  (%rbx,%r9,8),   %xmm3          # row i-1
        vaddsd  %xmm3, %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2           # * 0.2
        vmovsd  %xmm2, (%r11,%r9,8)
        incq    %r9
        jmp     .Lscal

.Lrowend:
        # Next row: while (i+1) < n-1
        incq    %r8
        cmpq    %rax, %r8
        jae     .Lhalfend

        leaq    (%rbx,%rsi,8), %rbx
        leaq    (%r10,%rsi,8), %r10
        leaq    (%r12,%rsi,8), %r12
        leaq    (%r11,%rsi,8), %r11
        jmp     .Lrow

.Lhalfend:
        # Swap source and destination, next half-step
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
