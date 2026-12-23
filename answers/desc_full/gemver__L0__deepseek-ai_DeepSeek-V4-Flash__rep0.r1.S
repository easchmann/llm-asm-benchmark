        .text
        .globl  gemver
        .type   gemver, @function

/* 
   Function: gemver
   Parameters (System V AMD64):
     rdi = n (long)
     xmm0 = alpha (double)
     xmm1 = beta (double)
     rsi = A (double*)
     rdx = u1
     rcx = v1
     r8  = u2
     r9  = v2
     stack: w (at 8(%rsp)), x (16), y (24), z (32)
*/
gemver:
        push    %rbp
        movq    %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        subq    $8, %rsp          /* alignment */

        /* Load stack arguments */
        movq     16(%rbp), %r10    /* w */
        movq     24(%rbp), %r11    /* x */
        movq     32(%rbp), %r12    /* y */
        movq     40(%rbp), %r13    /* z */

        /* Save n in r14 */
        movq    %rdi, %r14

        /* ---- Phase 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j] ---- */
        xorq    %r15, %r15          /* i = 0 */
.L1_outer:
        cmpq    %r14, %r15
        jge     .L1_done
        /* rbx = i*n */
        movq    %r15, %rbx
        imulq   %r14, %rbx
        /* Load u1[i], u2[i] */
        movsd   (%rdx,%r15,8), %xmm2    /* u1[i] */
        movsd   (%r8,%r15,8),  %xmm3    /* u2[i] */
        /* Broadcast to vectors */
        vbroadcastsd %xmm2, %ymm4
        vbroadcastsd %xmm3, %ymm5

        xorq    %rax, %rax          /* j = 0 */
.L1_inner:
        cmpq    %r14, %rax
        jge     .L1_next_i
        /* index = i*n + j */
        movq    %rbx, %rcx
        addq    %rax, %rcx
        /* Load v1[j], v2[j] */
        movsd   (%rcx,%rax,8), %xmm6    /* v1[j] */  /* rcx is v1 base */
        movsd   (%r9,%rax,8), %xmm7     /* v2[j] */
        /* Compute u1[i]*v1[j] + u2[i]*v2[j] */
        mulsd   %xmm2, %xmm6
        mulsd   %xmm3, %xmm7
        addsd   %xmm7, %xmm6
        /* Load A[i*n+j] and add */
        movsd   (%rsi,%rcx,8), %xmm7
        addsd   %xmm6, %xmm7
        movsd   %xmm7, (%rsi,%rcx,8)
        incq    %rax
        jmp     .L1_inner
.L1_next_i:
        incq    %r15
        jmp     .L1_outer
.L1_done:

        /* ---- Phase 2: x[i] += beta * A[j*n+i] * y[j] ---- */
        xorq    %r15, %r15
.L2_outer:
        cmpq    %r14, %r15
        jge     .L2_done
        /* x[i] initially unchanged; we accumulate in xmm6 */
        movsd   (%r11,%r15,8), %xmm6   /* x[i] */
        xorq    %rax, %rax             /* j */
.L2_inner:
        cmpq    %r14, %rax
        jge     .L2_store
        /* index = j*n + i */
        movq    %rax, %rcx
        imulq   %r14, %rcx
        addq    %r15, %rcx
        /* Load A[j*n+i] */
        movsd   (%rsi,%rcx,8), %xmm7
        /* Load y[j] */
        movsd   (%r12,%rax,8), %xmm8
        /* beta * A * y */
        mulsd   %xmm1, %xmm7
        mulsd   %xmm8, %xmm7
        addsd   %xmm7, %xmm6
        incq    %rax
        jmp     .L2_inner
.L2_store:
        movsd   %xmm6, (%r11,%r15,8)
        incq    %r15
        jmp     .L2_outer
.L2_done:

        /* ---- Phase 3: x[i] += z[i] ---- */
        xorq    %r15, %r15
.L3_loop:
        cmpq    %r14, %r15
        jge     .L3_done
        movsd   (%r13,%r15,8), %xmm6
        movsd   (%r11,%r15,8), %xmm7
        addsd   %xmm6, %xmm7
        movsd   %xmm7, (%r11,%r15,8)
        incq    %r15
        jmp     .L3_loop
.L3_done:

        /* ---- Phase 4: w[i] += alpha * A[i*n+j] * x[j] ---- */
        xorq    %r15, %r15
.L4_outer:
        cmpq    %r14, %r15
        jge     .L4_done
        movsd   (%r10,%r15,8), %xmm6   /* w[i] */
        xorq    %rax, %rax
.L4_inner:
        cmpq    %r14, %rax
        jge     .L4_store
        /* index = i*n + j */
        movq    %r15, %rcx
        imulq   %r14, %rcx
        addq    %rax, %rcx
        movsd   (%rsi,%rcx,8), %xmm7   /* A[i*n+j] */
        movsd   (%r11,%rax,8), %xmm8   /* x[j] */
        mulsd   %xmm0, %xmm7           /* alpha * A */
        mulsd   %xmm8, %xmm7
        addsd   %xmm7, %xmm6
        incq    %rax
        jmp     .L4_inner
.L4_store:
        movsd   %xmm6, (%r10,%r15,8)
        incq    %r15
        jmp     .L4_outer
.L4_done:

        /* Epilogue */
        addq    $8, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   gemver, .-gemver
