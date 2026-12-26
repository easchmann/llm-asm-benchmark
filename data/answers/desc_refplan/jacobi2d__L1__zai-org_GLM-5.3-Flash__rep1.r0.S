# jacobi2d: 5-point stencil Jacobi iterations with intermediate B steps.
# void jacobi2d(long tsteps, long n, double *A, double *B)
# System V AMD64: tsteps=%rdi, n=%rsi, A=%rdx, B=%rcx
# At&t syntax, GNU assembler.

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        push    %rbx
        push    %r12

        # 2*tsteps half-steps, swapping source/destination after each one
        lea     (%rdi,%rdi,1), %rdi

        # ymm15 = 0.2 broadcast
        vbroadcastsd .LC0(%rip), %ymm15

.Lstep:
        # byte stride of one row
        mov     %rsi, %rax
        sal     $3, %rax                # 8*n

        # row pointers into the source array (rdx = source):
        # rbx = row i-1 (starts at row 0), r10 = row i (row 1),
        # r12 = row i+1 (row 2), r11 = destination row i (row 1)
        mov     %rdx, %rbx
        lea     (%rdx,%rax), %r10
        lea     (%rdx,%rax,2), %r12
        lea     (%rcx,%rax), %r11

        mov     $1, %r8                 # row index i

.Lrow:
        # end of the vector part: 1 + ((n-2) & -4)
        lea     -2(%rsi), %rax
        and     $-4, %rax
        lea     1(%rax), %rax

        mov     $1, %r9                 # column index j

        # ---- vector part: 4 doubles per iteration ----
        cmp     %rax, %r9
        jae     .Lscal
.Lvec:
        vmovupd (%r10,%r9,8), %ymm0     # centre   A[i][j..j+3]
        vmovupd -8(%r10,%r9,8), %ymm1   # left     A[i][j-1..]
        vmovupd 8(%r10,%r9,8), %ymm2    # right    A[i][j+1..]
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd (%r12,%r9,8), %ymm1     # below    A[i+1][j..]
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%rbx,%r9,8), %ymm1     # above    A[i-1][j..]
        vaddpd  %ymm1, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%r9,8)

        add     $4, %r9
        cmp     %rax, %r9
        jb      .Lvec

.Lscal:
        # limit for scalar part: n-1 (i.e. while j < n-1)
        mov     %rsi, %rax
        dec     %rax
        cmp     %rax, %r9
        jae     .Lrowend

        # ---- scalar part: one double per iteration ----
.Lsc:
        vmovsd  (%r10,%r9,8), %xmm0     # centre
        vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0   # left
        vaddsd  8(%r10,%r9,8), %xmm0, %xmm0    # right
        vaddsd  (%r12,%r9,8), %xmm0, %xmm0     # below (i+1)
        vaddsd  (%rbx,%r9,8), %xmm0, %xmm0     # above (i-1)
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%r9,8)

        inc     %r9
        cmp     %rax, %r9
        jb      .Lsc

.Lrowend:
        # advance all four row pointers by one row (8*n bytes)
        mov     %rsi, %rax
        sal     $3, %rax
        add     %rax, %rbx
        add     %rax, %r10
        add     %rax, %r12
        add     %rax, %r11

        inc     %r8                     # next row; loop while i < n-1
        lea     1(%r8), %rax
        cmp     %rsi, %rax
        jb      .Lrow

        # swap source and destination, next half-step
        mov     %rdx, %rax
        mov     %rcx, %rdx
        mov     %rax, %rcx
        dec     %rdi
        jnz     .Lstep

        pop     %r12
        pop     %rbx
        vzeroupper
        ret

        .section .rodata
        .align 8
.LC0:   .double 0.2
