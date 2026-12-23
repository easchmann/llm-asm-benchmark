# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each time step:
#   B[i] = ((A[i-1] + A[i]) + A[i+1]) / 3.0   for 1 <= i <= n-2
#   A[i] = ((B[i-1] + B[i]) + B[i+1]) / 3.0   for 1 <= i <= n-2
#
# A true division by 3.0 is used, not a multiply by 1/3, so the
# results round the same way as the C expression.

        .section .rodata
        .align 8
.Lthree:
        .double 3.0

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        vbroadcastsd .Lthree(%rip), %ymm3   # {3.0, 3.0, 3.0, 3.0}
        leaq    -1(%rsi), %r8               # r8 = n-1: end of interior (exclusive)
        leaq    -4(%rsi), %r9               # r9 = n-4: vector loop runs while i < n-4

.Ltstep:
        # ---------- B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ----------
        movl    $1, %eax                    # i = 1 (zero-extends into rax)
.L1v:
        cmpq    %r9, %rax
        jge     .L1s                        # fewer than 4 interior points left
        vmovupd -8(%rdx,%rax,8), %ymm0      # A[i-1 .. i+2]
        vaddpd  (%rdx,%rax,8), %ymm0, %ymm0 # + A[i .. i+3]
        vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0 # + A[i+1 .. i+4]
        vdivpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx,%rax,8)        # B[i .. i+3]
        addq    $4, %rax
        jmp     .L1v
.L1s:
        cmpq    %r8, %rax
        jge     .L2                         # done with interior points
        vmovsd  -8(%rdx,%rax,8), %xmm0
        vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
        vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx,%rax,8)
        incq    %rax
        jmp     .L1s

        # ---------- A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ----------
.L2:
        movl    $1, %eax
.L2v:
        cmpq    %r9, %rax
        jge     .L2s
        vmovupd -8(%rcx,%rax,8), %ymm0
        vaddpd  (%rcx,%rax,8), %ymm0, %ymm0
        vaddpd  8(%rcx,%rax,8), %ymm0, %ymm0
        vdivpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx,%rax,8)
        addq    $4, %rax
        jmp     .L2v
.L2s:
        cmpq    %r8, %rax
        jge     .Lnext
        vmovsd  -8(%rcx,%rax,8), %xmm0
        vaddsd  (%rcx,%rax,8), %xmm0, %xmm0
        vaddsd  8(%rcx,%rax,8), %xmm0, %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx,%rax,8)
        incq    %rax
        jmp     .L2s

.Lnext:
        decq    %rdi
        jnz     .Ltstep

        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .note.GNU-stack,"",@progbits
