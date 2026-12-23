        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        /* System V AMD64: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r */
        movq    8(%rsp), %rax           /* catch the 7th argument before pushes */
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rsi, %rbx              /* rbx  = n                (row countdown) */
        movq    %rdx, %r12              /* r12  = a_ptr  -> A      (walks the whole matrix) */
        movq    %rcx, %r13              /* r13  = s_base -> s                      */
        movq    %r8,  %r14              /* r14  = q_ptr  -> q      (walks over rows) */
        movq    %rax, %r15              /* r15  = r_ptr  -> r      (walks over rows) */
        movq    %r9,  %rsi              /* rsi  = p_base -> p      (constant)      */

        movq    %rdi, %rax              /* rax  = m */
        movq    %rax, %rcx
        andq    $3,   %rcx              /* rcx  = t = m & 3   (scalar tail elements) */
        shrq    $2,   %rax              /* rax  = k = m >> 2  (32-byte chunks)       */
        movq    %rax, %rdi              /* rdi  = k                                   */

        /* ---------------------------------------------------------------
         * Zero the output vector s (its old contents are undefined):
         *   k * 4 doubles  (vector stores)  +  t * 1 double  (scalar stores)
         * --------------------------------------------------------------- */
        vxorpd  %ymm7, %ymm7, %ymm7     /* all-zero vector */
        movq    %r13, %rax              /* s_ptr = s */
        testq   %rdi, %rdi
        jz      .Lzero_tail
        movq    %rdi, %r10
.Lzero_vec:
        vmovupd %ymm7, (%rax)           /* write 4 zero doubles */
        addq    $32,  %rax
        decq    %r10
        jnz     .Lzero_vec
.Lzero_tail:
        testq   %rcx, %rcx
        jz      .Lzero_done
        movq    %rcx, %r11
.Lzero_tail_loop:
        vmovsd  %xmm7, (%rax)           /* write 1 zero double */
        addq    $8,   %rax
        decq    %r11
        jnz     .Lzero_tail_loop
.Lzero_done:

        /* ---------------------------------------------------------------
         * Row loop: exactly n iterations (n >= 1).
         *   a_ptr (%r12) is contiguous through A, so no i*m product is formed.
         *   Per row we simultaneously
         *       s[j] += A[i,j] * r[i]    and    q[i] += sum_j A[i,j] * p[j]
         * --------------------------------------------------------------- */
.Lrow:
        vbroadcastsd (%r15), %ymm0      /* ymm0 = r[i] splatted over 4 lanes */
        vxorpd  %ymm1, %ymm1, %ymm1     /* 4 partial sums of q[i]   */
        vxorpd  %ymm6, %ymm6, %ymm6     /* scalar tail sum of q[i]  */
        movq    %r13, %rax              /* s_ptr  = s */
        movq    %rsi, %rdx              /* p_ptr  = p */
        testq   %rdi, %rdi
        jz      .Ltail
        movq    %rdi, %r10

        /* 4-wide inner loop: j = 0 .. 4k-1 */
.Lvec:
        vmovupd (%r12), %ymm2           /* A chunk           */
        vmovupd (%rax), %ymm3           /* s chunk           */
        vmulpd  %ymm0, %ymm2, %ymm5     /* A * r[i]          */
        vaddpd  %ymm5, %ymm3, %ymm3
        vmovupd %ymm3, (%rax)           /* s += A * r[i]     */
        vmovupd (%rdx), %ymm4           /* p chunk           */
        vmulpd  %ymm4, %ymm2, %ymm5     /* A * p             */
        vaddpd  %ymm5, %ymm1, %ymm1     /* accumulate q[i]   */
        addq    $32, %r12
        addq    $32, %rax
        addq    $32, %rdx
        decq    %r10
        jnz     .Lvec

        /* scalar tail: j = 4k .. m-1  (t = m & 3 elements) */
.Ltail:
        testq   %rcx, %rcx
        jz      .Lrowend
        movq    %rcx, %r11
.Ltail_loop:
        vmovsd  (%r12), %xmm2           /* a = A[i,j]        */
        vmovsd  (%rax), %xmm3           /* old s[j]          */
        vmulsd  %xmm0, %xmm2, %xmm5     /* a * r[i]          */
        vaddsd  %xmm5, %xmm3, %xmm3
        vmovsd  %xmm3, (%rax)           /* s[j] += a * r[i]  */
        vmovsd  (%rdx), %xmm5           /* p[j]              */
        vmulsd  %xmm5, %xmm2, %xmm5     /* a * p[j]          */
        vaddsd  %xmm5, %xmm6, %xmm6     /* tail sum of q[i]  */
        addq    $8, %r12                /* 32*k + 8*t = 8*m, so a_ptr ends at next row */
        addq    $8, %rax
        addq    $8, %rdx
        decq    %r11
        jnz     .Ltail_loop

        /* ---- end of row: reduce and store q[i] ---- */
.Lrowend:
        vhaddpd     %ymm1, %ymm1, %ymm1     /* lane0 = x0+x1, lane2 = x2+x3 */
        vextractf128 $1, %ymm1, %xmm2       /* xmm2 = x2+x3                 */
        vaddsd      %xmm2, %xmm1, %xmm1     /* total of vector part          */
        vaddsd      %xmm6, %xmm1, %xmm1     /* plus scalar tail part         */
        vmovsd      %xmm1, (%r14)           /* q[i] = ...                    */
        addq    $8, %r14
        addq    $8, %r15
        decq    %rbx
        jnz     .Lrow

        /* ---------------------------------------------------------------
         * Epilogue
         * --------------------------------------------------------------- */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
