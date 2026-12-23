# void jacobi1d(long tsteps, long n, double *A, double *B)
# Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
# Each sweep reads one array and writes the other, so no element is read after
# being written in the same sweep. The code divides by 3.0 rather than
# multiplying by 1/3, and adds in the order (x[i-1] + x[i]) + x[i+1].
# Both choices keep the result bit-exact with the reference.

        .section .rodata
        .align 8
.Lthree:
        .double 3.0

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        vbroadcastsd .Lthree(%rip), %ymm15
        leaq    -1(%rsi), %r9            # exclusive end index = n-1

.Ltstep:
        # ---- B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ----
        movl    $1, %r8d
.Lv1:
        leaq    4(%r8), %rax
        cmpq    %r9, %rax
        jg      .Ls1
        vmovupd -8(%rdx,%r8,8), %ymm0
        vaddpd  (%rdx,%r8,8), %ymm0, %ymm0
        vaddpd  8(%rdx,%r8,8), %ymm0, %ymm0
        vdivpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx,%r8,8)
        movq    %rax, %r8
        jmp     .Lv1
.Ls1:
        cmpq    %r9, %r8
        jge     .Ld1
        vmovsd  -8(%rdx,%r8,8), %xmm0
        vaddsd  (%rdx,%r8,8), %xmm0, %xmm0
        vaddsd  8(%rdx,%r8,8), %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx,%r8,8)
        incq    %r8
        jmp     .Ls1
.Ld1:

        # ---- A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ----
        movl    $1, %r8d
.Lv2:
        leaq    4(%r8), %rax
        cmpq    %r9, %rax
        jg      .Ls2
        vmovupd -8(%rcx,%r8,8), %ymm0
        vaddpd  (%rcx,%r8,8), %ymm0, %ymm0
        vaddpd  8(%rcx,%r8,8), %ymm0, %ymm0
        vdivpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx,%r8,8)
        movq    %rax, %r8
        jmp     .Lv2
.Ls2:
        cmpq    %r9, %r8
        jge     .Ld2
        vmovsd  -8(%rcx,%r8,8), %xmm0
        vaddsd  (%rcx,%r8,8), %xmm0, %xmm0
        vaddsd  8(%rcx,%r8,8), %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx,%r8,8)
        incq    %r8
        jmp     .Ls2
.Ld2:

        decq    %rdi
        jnz     .Ltstep

        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .note.GNU-stack,"",@progbits
