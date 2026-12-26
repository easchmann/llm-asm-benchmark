# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %r12
        pushq   %r13
        pushq   %r14

        leaq    0(,%rsi,8), %r10        # r10 = m*8 (row stride of A)
        leaq    0(,%rdi,8), %r13        # r13 = n*8 (row stride of C)
        leaq    -3(%rsi), %r14          # r14 = m-3 (vector loop limit)

        xorq    %r8, %r8                # i = 0
        movq    %rcx, %r9               # r9 = &A[i][0]
.Lrow_i:
        cmpq    %rdi, %r8
        jge     .Ldone

        xorq    %r11, %r11              # j = 0
        movq    %rcx, %r12              # r12 = &A[j][0]
.Lcol_j:
        cmpq    %r8, %r11
        jg      .Lnext_i

        vxorpd  %ymm2, %ymm2, %ymm2
        xorq    %rax, %rax              # k = 0
.Lvec_k:
        cmpq    %r14, %rax
        jge     .Lvec_done
        vmovupd (%r9,%rax,8), %ymm3
        vmulpd  (%r12,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    $4, %rax
        jmp     .Lvec_k
.Lvec_done:
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
.Lscal_k:
        cmpq    %rsi, %rax
        jge     .Lscal_done
        vmovsd  (%r9,%rax,8), %xmm3
        vmulsd  (%r12,%rax,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        incq    %rax
        jmp     .Lscal_k
.Lscal_done:
        vmulsd  %xmm0, %xmm2, %xmm2             # alpha * dot
        vmovsd  (%rdx,%r11,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3             # beta * C[i][j]
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx,%r11,8)

        incq    %r11
        addq    %r10, %r12
        jmp     .Lcol_j

.Lnext_i:
        incq    %r8
        addq    %r10, %r9
        addq    %r13, %rdx
        jmp     .Lrow_i

.Ldone:
        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        ret
        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
