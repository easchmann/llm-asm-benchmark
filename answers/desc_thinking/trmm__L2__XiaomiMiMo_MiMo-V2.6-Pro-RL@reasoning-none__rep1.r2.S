        .text
        .globl trmm
        .type trmm, @function
trmm:
        /* Save rbp for stack alignment and use it to preserve n */
        push    %rbp
        mov     %rsp, %rbp
        push    %r12
        push    %r13
        push    %r14

        mov     %rdx, %r10              /* r10 = A */
        mov     %rcx, %r11              /* r11 = B */
        mov     %rsi, %r12              /* r12 = n */
        mov     %rdi, %r13              /* r13 = m */
        /* xmm0 = alpha (preserved) */
        xor     %r14, %r14              /* r14 = i */

.Li_loop:
        cmp     %r13, %r14
        jge     .Ldone

        /* r9 = &B[i*n] */
        mov     %r14, %rax
        imul    %r12, %rax
        lea     (%r11, %rax, 8), %r9

        /* ---- Scale row i by alpha ---- */
        vmovddup %xmm0, %xmm1
        vinsertf128 $1, %xmm1, %ymm1, %ymm1

        mov     %r12, %rdx              /* rdx = n */
        mov     %r9, %rcx               /* rcx = ptr */

        mov     %rdx, %rax
        shr     $2, %rax
        test    %rax, %rax
        jz      .Lscale_scalar

.Lscale_vec:
        vmovupd (%rcx), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rcx)
        add     $32, %rcx
        dec     %rax
        jnz     .Lscale_vec

        and     $3, %rdx

.Lscale_scalar:
        test    %rdx, %rdx
        jz      .Lscale_done

.Lscale_scalar_loop:
        vmovsd  (%rcx), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%rcx)
        add     $8, %rcx
        dec     %rdx
        jnz     .Lscale_scalar_loop

.Lscale_done:

        /* ---- Accumulate: for k = i+1 .. m-1 ---- */
        lea     1(%r14), %r8            /* r8 = k */

.Lk_loop:
        cmp     %r13, %r8
        jge     .Lk_done

        /* a_ki = alpha * A[k*m + i] */
        mov     %r8, %rax
        imul    %r13, %rax              /* k * m */
        add     %r14, %rax              /* k*m + i */
        vmovsd  (%r10, %rax, 8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2     /* a_ki = alpha * A[k,i] */
        vbroadcastsd %xmm2, %ymm2

        /* rcx = &B[k*n] */
        mov     %r8, %rax
        imul    %r12, %rax
        lea     (%r11, %rax, 8), %rcx

        /* rdx = running ptr on row i (starts at r9) */
        mov     %r9, %rdx
        mov     %r12, %rsi              /* rsi = n (temporary counter) */

        mov     %rsi, %rax
        shr     $2, %rax
        test    %rax, %rax
        jz      .Lacc_scalar

.Lacc_vec:
        vmovupd (%rdx), %ymm3
        vmovupd (%rcx), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%rdx)
        add     $32, %rdx
        add     $32, %rcx
        dec     %rax
        jnz     .Lacc_vec

        and     $3, %rsi

.Lacc_scalar:
        test    %rsi, %rsi
        jz      .Lacc_done

.Lacc_scalar_loop:
        vmovsd  (%rdx), %xmm3
        vmovsd  (%rcx), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, (%rdx)
        add     $8, %rdx
        add     $8, %rcx
        dec     %rsi
        jnz     .Lacc_scalar_loop

.Lacc_done:
        inc     %r8
        jmp     .Lk_loop

.Lk_done:
        inc     %r14
        jmp     .Li_loop

.Ldone:
        vzeroupper
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        ret

        .size trmm, .-trmm
