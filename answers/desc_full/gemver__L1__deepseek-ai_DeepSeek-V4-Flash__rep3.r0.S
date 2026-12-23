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
        sub     $8, %rsp

        /* Arguments:
         * rdi = n, rsi = alpha, rdx = beta,
         * rcx = A, r8 = u1, r9 = v1,
         * stack: u2, v2, w, x, y, z
         * (after ret addr: 8(%rbp)=u2, 16(%rbp)=v2, 24(%rbp)=w,
         *  32(%rbp)=x, 40(%rbp)=y, 48(%rbp)=z)
         */
        mov     %rdi, %rbx              /* n */
        movsd   %xmm0, 0(%rbp)          /* store alpha original */
        movsd   %xmm1, 8(%rbp)          /* store beta original */

        /* First loop: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] */
        mov     %rcx, %r15              /* A */
        mov     8(%rbp), %r14           /* u2 */
        mov     16(%rbp), %r13          /* v2 */
        xor     %r12d, %r12d            /* i = 0 */
.L1_outer:
        cmp     %rbx, %r12
        jge     .L1_done
        mov     %r12, %rax
        imul    %rbx, %rax
        lea     (%r15,%rax,8), %r10     /* &A[i][0] */
        movsd   (%r8,%r12,8), %xmm2     /* u1[i] */
        movsd   (%r14,%r12,8), %xmm3    /* u2[i] */
        vbroadcastsd %xmm2, %ymm4       /* u1[i] broadcast */
        vbroadcastsd %xmm3, %ymm5       /* u2[i] broadcast */
        xor     %eax, %eax              /* j = 0 */
.L1_inner:
        cmp     %rbx, %rax
        jge     .L1_next_i
        vmovupd (%r10,%rax,8), %ymm0    /* load 4 A[i][j] */
        vmovupd (%r9,%rax,8), %ymm1     /* v1[j..j+3] */
        vmovupd (%r13,%rax,8), %ymm2    /* v2[j..j+3] */
        vfmadd231pd %ymm4, %ymm1, %ymm0 /* A += u1[i]*v1[j] */
        vfmadd231pd %ymm5, %ymm2, %ymm0 /* A += u2[i]*v2[j] */
        vmovupd %ymm0, (%r10,%rax,8)
        add     $4, %rax
        jmp     .L1_inner
.L1_next_i:
        inc     %r12
        jmp     .L1_outer
.L1_done:

        /* Now compute the new x: x[i] = x[i] + beta * sum_j A[j][i] * y[j] + z[i] */
        mov     32(%rbp), %r10          /* x */
        mov     40(%rbp), %r11          /* y */
        mov     48(%rbp), %rcx          /* z */
        movsd   8(%rbp), %xmm6          /* beta */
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
        /* A[j][i] at A + j*n + i */
        mov     %rax, %rdx
        imul    %rbx, %rdx              /* j*n */
        add     %r12, %rdx              /* + i */
        lea     (%r15,%rdx,8), %rdx
        vmovupd (%rdx), %ymm1           /* load 4 A[j][i] (i,i+1,i+2,i+3) */
        vmovupd (%r11,%rax,8), %ymm2    /* y[j..j+3] */
        vfmadd231pd %ymm2, %ymm1, %ymm0 /* sum += y[j]*A[j][i] */
        add     $4, %rax
        jmp     .L2_inner
.L2_sum_done:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm0, %xmm1, %xmm0     /* horizontal add */
        vhaddpd  %xmm0, %xmm0, %xmm0
        vmovsd   %xmm0, %xmm1
        /* multiply by beta and add x[i] + z[i] */
        vmulpd   %ymm7, %ymm0, %ymm0    /* beta * sum */
        vmovsd   %ymm0, %xmm0
        addpd    (%r10,%r12,8), %xmm0   /* + x[i] */
        addpd    (%rcx,%r12,8), %xmm0   /* + z[i] */
        vmovsd   %xmm0, (%r10,%r12,8)
        inc     %r12
        jmp     .L2_outer
.L2_done:

        /* Finally: w[i] = w[i] + alpha * sum_j A[i][j] * x[j] */
        mov     24(%rbp), %r11          /* w */
        mov     32(%rbp), %r10          /* x */
        movsd   0(%rbp), %xmm6          /* alpha */
        vbroadcastsd %xmm6, %ymm7
        xor     %r12d, %r12d            /* i = 0 */
.L3_outer:
        cmp     %rbx, %r12
        jge     .L3_done
        mov     %r12, %rax
        imul    %rbx, %rax
        lea     (%r15,%rax,8), %r13     /* &A[i][0] */
        vxorpd  %ymm0, %ymm0, %ymm0    /* sum = 0 */
        xor     %eax, %eax              /* j = 0 */
.L3_inner:
        cmp     %rbx, %rax
        jge     .L3_sum_done
        vmovupd (%r13,%rax,8), %ymm1    /* A[i][j] */
        vmovupd (%r10,%rax,8), %ymm2    /* x[j] */
        vfmadd231pd %ymm2, %ymm1, %ymm0 /* sum += x[j]*A[i][j] */
        add     $4, %rax
        jmp     .L3_inner
.L3_sum_done:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm0, %xmm1, %xmm0
        vhaddpd  %xmm0, %xmm0, %xmm0
        vmulpd   %ymm7, %ymm0, %ymm0    /* alpha * sum */
        vmovsd   %ymm0, %xmm0
        addpd    (%r11,%r12,8), %xmm0   /* + w[i] */
        vmovsd   %xmm0, (%r11,%r12,8)
        inc     %r12
        jmp     .L3_outer
.L3_done:

        add     $8, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   gemver, .-gemver
        .section        .note.GNU-stack,"",@progbits
