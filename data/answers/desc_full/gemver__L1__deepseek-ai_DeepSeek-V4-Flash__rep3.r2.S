/* gemver.S — x86-64 AT&T syntax, System V ABI */
        .text
        .globl  gemver
        .type   gemver, @function

gemver:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $80, %rsp               /* room for saved pointers and temps */

        /* Stack layout (relative to rbp):
         * -8(%rbp)  = alpha
         * -16(%rbp) = beta
         * -24(%rbp) = u1
         * -32(%rbp) = v1
         * -40(%rbp) = u2
         * -48(%rbp) = v2
         * -56(%rbp) = w
         * -64(%rbp) = x
         * -72(%rbp) = y
         * -80(%rbp) = z
         */

        /* Save all pointers we'll need */
        mov     %rdi, %rbx              /* n */
        movsd   %xmm0, -8(%rbp)         /* alpha */
        movsd   %xmm1, -16(%rbp)        /* beta */
        mov     %rcx, %r15              /* A */
        mov     %r8, -24(%rbp)          /* u1 */
        mov     %r9, -32(%rbp)          /* v1 */
        mov     16(%rbp), %rax
        mov     %rax, -40(%rbp)         /* u2 */
        mov     24(%rbp), %rax
        mov     %rax, -48(%rbp)         /* v2 */
        mov     32(%rbp), %rax
        mov     %rax, -56(%rbp)         /* w */
        mov     40(%rbp), %rax
        mov     %rax, -64(%rbp)         /* x */
        mov     48(%rbp), %rax
        mov     %rax, -72(%rbp)         /* y */
        mov     56(%rbp), %rax
        mov     %rax, -80(%rbp)         /* z */

        /* First loop: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] */
        xor     %r12d, %r12d            /* i = 0 */
.L1_outer:
        cmp     %rbx, %r12
        jge     .L1_done
        mov     %r12, %rax
        imul    %rbx, %rax
        lea     (%r15,%rax,8), %r13     /* &A[i][0] */
        mov     -24(%rbp), %rax
        movsd   (%rax,%r12,8), %xmm2    /* u1[i] */
        mov     -40(%rbp), %rax
        movsd   (%rax,%r12,8), %xmm3    /* u2[i] */
        vbroadcastsd %xmm2, %ymm4       /* u1[i] broadcast */
        vbroadcastsd %xmm3, %ymm5       /* u2[i] broadcast */
        xor     %eax, %eax              /* j = 0 */
.L1_inner:
        cmp     %rbx, %rax
        jge     .L1_next_i
        /* Check if we can do 4 at a time */
        mov     %rbx, %rdx
        sub     %rax, %rdx
        cmp     $4, %rdx
        jl      .L1_scalar
        vmovupd (%r13,%rax,8), %ymm0    /* load 4 A[i][j] */
        mov     -32(%rbp), %rcx
        vmovupd (%rcx,%rax,8), %ymm1    /* v1[j..j+3] */
        mov     -48(%rbp), %rcx
        vmovupd (%rcx,%rax,8), %ymm2    /* v2[j..j+3] */
        vfmadd231pd %ymm4, %ymm1, %ymm0 /* A += u1[i]*v1[j] */
        vfmadd231pd %ymm5, %ymm2, %ymm0 /* A += u2[i]*v2[j] */
        vmovupd %ymm0, (%r13,%rax,8)
        add     $4, %rax
        jmp     .L1_inner
.L1_scalar:
        mov     -32(%rbp), %rcx
        movsd   (%rcx,%rax,8), %xmm0    /* v1[j] */
        mov     -48(%rbp), %rcx
        movsd   (%rcx,%rax,8), %xmm1    /* v2[j] */
        vfmadd231sd %xmm4, %xmm0, %xmm2 /* temp = u1[i]*v1[j] */
        vfmadd231sd %xmm5, %xmm1, %xmm2 /* temp += u2[i]*v2[j] */
        movsd   (%r13,%rax,8), %xmm0
        vaddsd  %xmm0, %xmm2, %xmm0
        vmovsd  %xmm0, (%r13,%rax,8)
        inc     %rax
        jmp     .L1_inner
.L1_next_i:
        inc     %r12
        jmp     .L1_outer
.L1_done:

        /* Second loop: x[i] = x[i] + beta * sum_j A[j][i] * y[j] + z[i] */
        mov     -64(%rbp), %r10         /* x */
        mov     -72(%rbp), %r11         /* y */
        mov     -80(%rbp), %rcx         /* z */
        movsd   -16(%rbp), %xmm6        /* beta */
        vbroadcastsd %xmm6, %ymm7       /* broadcast beta */
        xor     %r12d, %r12d            /* i = 0 */
.L2_outer:
        cmp     %rbx, %r12
        jge     .L2_done
        vxorpd  %ymm0, %ymm0, %ymm0    /* sum = 0 */
        xor     %eax, %eax              /* j = 0 */
.L2_inner:
        cmp     %rbx, %rax
        jge     .L2_sum_done
        /* Check if we can do 4 at a time */
        mov     %rbx, %rdx
        sub     %rax, %rdx
        cmp     $4, %rdx
        jl      .L2_scalar
        /* A[j][i] at A + j*n + i */
        mov     %rax, %rdx
        imul    %rbx, %rdx
        add     %r12, %rdx
        lea     (%r15,%rdx,8), %rdx
        vmovupd (%rdx), %ymm1           /* load 4 A[j][i..i+3] */
        vmovupd (%r11,%rax,8), %ymm2    /* y[j..j+3] */
        vfmadd231pd %ymm2, %ymm1, %ymm0 /* sum += y[j]*A[j][i] */
        add     $4, %rax
        jmp     .L2_inner
.L2_scalar:
        mov     %rax, %rdx
        imul    %rbx, %rdx
        add     %r12, %rdx
        movsd   (%r15,%rdx,8), %xmm1    /* A[j][i] */
        movsd   (%r11,%rax,8), %xmm2    /* y[j] */
        vfmadd231sd %xmm2, %xmm1, %xmm0 /* sum += y[j]*A[j][i] */
        inc     %rax
        jmp     .L2_inner
.L2_sum_done:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm0, %xmm1, %xmm0
        vhaddpd  %xmm0, %xmm0, %xmm0
        vmulpd   %xmm7, %xmm0, %xmm0    /* beta * sum */
        vaddsd   (%r10,%r12,8), %xmm0, %xmm0
        vaddsd   (%rcx,%r12,8), %xmm0, %xmm0
        vmovsd   %xmm0, (%r10,%r12,8)
        inc     %r12
        jmp     .L2_outer
.L2_done:

        /* Third loop: w[i] = w[i] + alpha * sum_j A[i][j] * x[j] */
        mov     -56(%rbp), %r11         /* w */
        mov     -64(%rbp), %r10         /* x */
        movsd   -8(%rbp), %xmm6         /* alpha */
        vbroadcastsd %xmm6, %ymm7
        xor     %r12d, %r12d            /* i = 0 */
.L3_outer:
        cmp     %rbx, %r12
        jge     .L3_done
        mov     %r12, %rax
        imul    %rbx, %rax
        lea     (%r15,%rax,8), %r13     /* &A[i][0] */
        vxorpd  %ymm0, %ymm0, %ymm0
        xor     %eax, %eax              /* j = 0 */
.L3_inner:
        cmp     %rbx, %rax
        jge     .L3_sum_done
        /* Check if we can do 4 at a time */
        mov     %rbx, %rdx
        sub     %rax, %rdx
        cmp     $4, %rdx
        jl      .L3_scalar
        vmovupd (%r13,%rax,8), %ymm1    /* A[i][j] */
        vmovupd (%r10,%rax,8), %ymm2    /* x[j] */
        vfmadd231pd %ymm2, %ymm1, %ymm0
        add     $4, %rax
        jmp     .L3_inner
.L3_scalar:
        movsd   (%r13,%rax,8), %xmm1    /* A[i][j] */
        movsd   (%r10,%rax,8), %xmm2    /* x[j] */
        vfmadd231sd %xmm2, %xmm1, %xmm0
        inc     %rax
        jmp     .L3_inner
.L3_sum_done:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm0, %xmm1, %xmm0
        vhaddpd  %xmm0, %xmm0, %xmm0
        vmulpd   %xmm7, %xmm0, %xmm0    /* alpha * sum */
        vaddsd   (%r11,%r12,8), %xmm0, %xmm0
        vmovsd   %xmm0, (%r11,%r12,8)
        inc     %r12
        jmp     .L3_outer
.L3_done:

        add     $80, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   gemver, .-gemver
        .section        .note.GNU-stack,"",@progbits
