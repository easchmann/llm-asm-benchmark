/*
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * One Jacobi step is two half-steps:
 *      B <- stencil(A),   A <- stencil(B)
 * A half-step writes only interior elements 1 <= i,j <= n-2 of the
 * destination from the source.  Starting with source = A and
 * destination = B and swapping after every half-step, 2*tsteps
 * half-steps reproduce exactly the C reference behaviour.
 *
 * Registers:
 *   rdi  = remaining number of half-steps (2 * tsteps)
 *   rsi  = n
 *   rdx  = base pointer of the source matrix
 *   rcx  = base pointer of the destination matrix
 *   r13  = row stride in bytes = 8*n
 *   r14  = n-1  (exclusive column bound == inclusive column end-1,
 *               and row bound i < n-1)
 *   rax  = one past the end of the vector part = 1 + ((n-2) & -4)
 *   r8   = row index i        r9  = column index j
 *   r10  = source row i       r11 = destination row i
 *   rbx  = source row i-1     r12 = source row i+1
 *   ymm15 = 0.2 broadcast, ymm0/ymm1 = temporaries
 */

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        testq   %rdi, %rdi              # nothing to do for tsteps == 0
        jz      .Ldone

        addq    %rdi, %rdi              # rdi = 2 * tsteps half-steps

        leaq    (,%rsi,8), %r13         # stride = 8 * n bytes
        leaq    -1(%rsi), %r14          # n-1
        leaq    -2(%rsi), %rax          # n-2
        andq    $-4, %rax               # ((n-2) & -4)
        incq    %rax                    # 1 + ((n-2) & -4)

        vbroadcastsd .LC0(%rip), %ymm15

.Lstep:                                 # ---- one half-step ----
        movq    %rdx, %rbx              # source row 0   (i-1 for i=1)
        movq    %rdx, %r10
        addq    %r13, %r10              # source row 1   (i)
        movq    %rdx, %r12
        addq    %r13, %r12
        addq    %r13, %r12              # source row 2   (i+1)
        movq    %rcx, %r11
        addq    %r13, %r11              # destination row 1

        movq    $1, %r8                 # i = 1

.Lrow:
        cmpq    %r14, %r8               # i < n-1 ?  (i runs 1 .. n-2)
        jge     .Lrowend

        movq    $1, %r9                 # j = 1

.Lvec:                                  # ---- vector part: 4 columns ----
        cmpq    %rax, %r9
        jge     .Lscalar

        vmovupd         (%r10,%r9,8), %ymm0     # centre  src(i, j..j+3)
        vmovupd     -8(%r10,%r9,8), %ymm1       # left    src(i, j-1..j+2)
        vaddpd          %ymm1, %ymm0, %ymm0
        vmovupd      8(%r10,%r9,8), %ymm1       # right   src(i, j+1..j+4)
        vaddpd          %ymm1, %ymm0, %ymm0
        vmovupd         (%r12,%r9,8), %ymm1     # below   src(i+1, j..j+3)
        vaddpd          %ymm1, %ymm0, %ymm0
        vmovupd         (%rbx,%r9,8), %ymm1     # above   src(i-1, j..j+3)
        vaddpd          %ymm1, %ymm0, %ymm0
        vmulpd          %ymm15, %ymm0, %ymm0    # * 0.2
        vmovupd         %ymm0, (%r11,%r9,8)     # dst(i, j..j+3)

        addq    $4, %r9
        jmp     .Lvec

.Lscalar:                               # ---- scalar tail: 0..3 columns ----
        cmpq    %r14, %r9               # j < n-1 ?  (j runs 1 .. n-2)
        jge     .Lrownext

        vmovsd          (%r10,%r9,8), %xmm0     # centre
        vaddsd      -8(%r10,%r9,8), %xmm0, %xmm0
        vaddsd       8(%r10,%r9,8), %xmm0, %xmm0
        vaddsd          (%r12,%r9,8), %xmm0, %xmm0
        vaddsd          (%rbx,%r9,8), %xmm0, %xmm0
        vmulsd          %xmm15, %xmm0, %xmm0
        vmovsd          %xmm0, (%r11,%r9,8)

        incq    %r9
        jmp     .Lscalar

.Lrownext:                              # ---- next row ----
        movq    %r10, %rbx              # row i   becomes row i-1
        addq    %r13, %r10              # row i+1 becomes row i
        addq    %r13, %r12              # row i+2 becomes row i+1
        addq    %r13, %r11              # destination row advances
        incq    %r8
        jmp     .Lrow

.Lrowend:                               # ---- next half-step ----
        xchg    %rdx, %rcx              # source <- destination, and back
        decq    %rdi
        jnz     .Lstep

.Ldone:
        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align  8
.LC0:
        .double 0.2
