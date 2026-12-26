        .text
        .globl  trmm
        .type   trmm, @function
# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#   r9  = i, r8  = &B[i][0], r11 = k, r10 = &B[k][0]
#   rax = &A[k][i], rbx = j, r12 = n & -4
#   ymm0 = alpha x4, ymm2 = A[k][i] x4, ymm3/ymm4 = temporaries
trmm:
        pushq   %rbx
        pushq   %r12

        movq    %rsi, %r12              # r12 = n & -4 (vector column limit)
        andq    $-4, %r12

        vbroadcastsd %xmm0, %ymm0       # ymm0 = {alpha,alpha,alpha,alpha}

        xorl    %r9d, %r9d              # i = 0
        movq    %rcx, %r8               # r8 = &B[0][0]
.Lrow_loop:
        cmpq    %rdi, %r9
        jge     .Ldone

        # rax = &A[i+1][i] = A + 8*((i+1)*m + i)
        leaq    1(%r9), %rax
        imulq   %rdi, %rax
        addq    %r9, %rax
        leaq    (%rdx,%rax,8), %rax

        leaq    (%r8,%rsi,8), %r10      # r10 = &B[i+1][0]
        leaq    1(%r9), %r11            # k = i + 1
.Lk_loop:
        cmpq    %rdi, %r11
        jge     .Lk_done

        vbroadcastsd (%rax), %ymm2      # ymm2/xmm2 = A[k][i]
        xorl    %ebx, %ebx              # j = 0
.Lj_vec:
        cmpq    %r12, %rbx
        jge     .Lj_scalar
        vmovupd (%r8,%rbx,8), %ymm3     # B[i][j..j+3]
        vmovupd (%r10,%rbx,8), %ymm4    # B[k][j..j+3]
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%r8,%rbx,8)
        addq    $4, %rbx
        jmp     .Lj_vec
.Lj_scalar:
        cmpq    %rsi, %rbx
        jge     .Lj_done
        vmovsd  (%r10,%rbx,8), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  (%r8,%rbx,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%rbx,8)
        addq    $1, %rbx
        jmp     .Lj_scalar
.Lj_done:
        leaq    (%rax,%rdi,8), %rax     # &A[k+1][i]
        leaq    (%r10,%rsi,8), %r10     # &B[k+1][0]
        addq    $1, %r11
        jmp     .Lk_loop
.Lk_done:
        # B[i][j] *= alpha for all j
        xorl    %ebx, %ebx
.Lscale_vec:
        cmpq    %r12, %rbx
        jge     .Lscale_scalar
        vmovupd (%r8,%rbx,8), %ymm3
        vmulpd  %ymm0, %ymm3, %ymm3
        vmovupd %ymm3, (%r8,%rbx,8)
        addq    $4, %rbx
        jmp     .Lscale_vec
.Lscale_scalar:
        cmpq    %rsi, %rbx
        jge     .Lscale_done
        vmovsd  (%r8,%rbx,8), %xmm3
        vmulsd  %xmm0, %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%rbx,8)
        addq    $1, %rbx
        jmp     .Lscale_scalar
.Lscale_done:
        leaq    (%r8,%rsi,8), %r8       # &B[i+1][0]
        addq    $1, %r9
        jmp     .Lrow_loop
.Ldone:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   trmm, .-trmm
        .section .note.GNU-stack,"",@progbits
