# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
# Each time step:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for 1 <= i <= n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for 1 <= i <= n-2

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        vbroadcastsd .Lthree(%rip), %ymm15   # 3.0 in every lane
        leaq    -1(%rsi), %r8                # r8 = n-1, exclusive end index

.Ltstep:
        # ---------- pass 1: A -> B ----------
        movl    $1, %eax                     # i = 1
.L1vec:
        leaq    4(%rax), %r9
        cmpq    %r8, %r9                     # need i+4 <= n-1
        ja      .L1scalar
        vmovupd -8(%rdx,%rax,8), %ymm0       # A[i-1..i+2]
        vaddpd  (%rdx,%rax,8), %ymm0, %ymm0  # + A[i..i+3]
        vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0 # + A[i+1..i+4]
        vdivpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx,%rax,8)
        movq    %r9, %rax
        jmp     .L1vec
.L1scalar:
        cmpq    %r8, %rax
        jae     .L1done
        vmovsd  -8(%rdx,%rax,8), %xmm0
        vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
        vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx,%rax,8)
        incq    %rax
        jmp     .L1scalar
.L1done:

        # ---------- pass 2: B -> A ----------
        movl    $1, %eax
.L2vec:
        leaq    4(%rax), %r9
        cmpq    %r8, %r9
        ja      .L2scalar
        vmovupd -8(%rcx,%rax,8), %ymm0
        vaddpd  (%rcx,%rax,8), %ymm0, %ymm0
        vaddpd  8(%rcx,%rax,8), %ymm0, %ymm0
        vdivpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx,%rax,8)
        movq    %r9, %rax
        jmp     .L2vec
.L2scalar:
        cmpq    %r8, %rax
        jae     .L2done
        vmovsd  -8(%rcx,%rax,8), %xmm0
        vaddsd  (%rcx,%rax,8), %xmm0, %xmm0
        vaddsd  8(%rcx,%rax,8), %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx,%rax,8)
        incq    %rax
        jmp     .L2scalar
.L2done:

        decq    %rdi
        jnz     .Ltstep

        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align  8
.Lthree:
        .double 3.0

        .section .note.GNU-stack,"",@progbits
