        .text
        .p2align 4
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* rdi  = number of half-steps = 2 * tsteps                */
        /* rdx  = source array, rcx = destination array             */
        addq    %rdi, %rdi

        /* r15 = byte stride of one i-plane = 8 * n * n             */
        movq    %rsi, %r15
        imulq   %rsi, %r15              /* n * n                  */
        salq    $3, %r15                /* 8 * n * n              */

        /* ymm15 = {0.125, 0.125, 0.125, 0.125}                    */
        vmovapd .LC0(%rip), %ymm15

        .p2align 4
.L_half_step:
        testq   %rdi, %rdi
        jle     .L_done

        movq    $1, %r8                 /* i = 1                  */
.L_i_loop:
        leaq    -1(%rsi), %rax
        cmpq    %rax, %r8               /* i < n-1 ?              */
        jge     .L_half_step_end

        movq    $1, %r9                 /* j = 1                  */
.L_j_loop:
        leaq    -1(%rsi), %rax
        cmpq    %rax, %r9               /* j < n-1 ?              */
        jge     .L_i_next

        /* byte offset of element (i, j, 0) = 8 * n * (i*n + j)    */
        movq    %r8, %r10
        imulq   %rsi, %r10              /* i * n                  */
        addq    %r9, %r10               /* i * n + j              */
        imulq   %rsi, %r10              /* (i*n + j) * n          */
        salq    $3, %r10                /* byte offset            */

        leaq    (%rdx,%r10), %rax       /* source line      (i,j) */
        leaq    (%rcx,%r10), %r14       /* destination line (i,j) */

        movq    %rax, %rbx
        subq    %r15, %rbx              /* source line      (i-1,j) */
        movq    %rax, %rbp
        addq    %r15, %rbp              /* source line      (i+1,j) */

        imulq   $8, %rsi, %r10          /* 8 * n                  */
        movq    %rax, %r12
        subq    %r10, %r12              /* source line      (i,j-1) */
        movq    %rax, %r13
        addq    %r10, %r13              /* source line      (i,j+1) */

        /* r11 = end of vector part over k = 1 + ((n-2) & -4)      */
        leaq    -2(%rsi), %r11
        andq    $-4, %r11
        incq    %r11

        movq    $1, %r10                /* k = 1                  */
        .p2align 4
.L_k_vec_loop:
        cmpq    %r11, %r10
        jge     .L_k_scl

        /* c = source(i, j, k)                                     */
        vmovupd (%rax,%r10,8), %ymm0
        vaddpd  %ymm0, %ymm0, %ymm2             /* c + c          */

        /* d_i = (i+1) - (c+c) + (i-1)                             */
        vmovupd (%rbp,%r10,8), %ymm1
        vsubpd  %ymm2, %ymm1, %ymm1
        vaddpd  (%rbx,%r10,8), %ymm1, %ymm1
        vmulpd  %ymm15, %ymm1, %ymm1            /* 0.125 * d_i    */
        vaddpd  %ymm1, %ymm0, %ymm3             /* c + 0.125*d_i  */

        /* d_j = (j+1) - (c+c) + (j-1)                             */
        vmovupd (%r13,%r10,8), %ymm1
        vsubpd  %ymm2, %ymm1, %ymm1
        vaddpd  (%r12,%r10,8), %ymm1, %ymm1
        vmulpd  %ymm15, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm3, %ymm3

        /* d_k = (k+1) - (c+c) + (k-1)                             */
        vmovupd 8(%rax,%r10,8), %ymm1
        vsubpd  %ymm2, %ymm1, %ymm1
        vaddpd  -8(%rax,%r10,8), %ymm1, %ymm1
        vmulpd  %ymm15, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm3, %ymm3

        vmovupd %ymm3, (%r14,%r10,8)            /* destination    */

        addq    $4, %r10
        jmp     .L_k_vec_loop

        .p2align 4
.L_k_scl:
        /* scalar leftovers: k while k < n-1                       */
        leaq    -1(%rsi), %r11
.L_k_scl_loop:
        cmpq    %r11, %r10
        jge     .L_j_next

        vmovsd  (%rax,%r10,8), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm2             /* c + c          */

        vmovsd  (%rbp,%r10,8), %xmm1
        vsubsd  %xmm2, %xmm1, %xmm1
        vaddsd  (%rbx,%r10,8), %xmm1, %xmm1
        vmulsd  %xmm15, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm3

        vmovsd  (%r13,%r10,8), %xmm1
        vsubsd  %xmm2, %xmm1, %xmm1
        vaddsd  (%r12,%r10,8), %xmm1, %xmm1
        vmulsd  %xmm15, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm3, %xmm3

        vmovsd  8(%rax,%r10,8), %xmm1
        vsubsd  %xmm2, %xmm1, %xmm1
        vaddsd  -8(%rax,%r10,8), %xmm1, %xmm1
        vmulsd  %xmm15, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm3, %xmm3

        vmovsd  %xmm3, (%r14,%r10,8)

        incq    %r10
        jmp     .L_k_scl_loop

.L_j_next:
        incq    %r9
        jmp     .L_j_loop

.L_i_next:
        incq    %r8
        jmp     .L_i_loop

.L_half_step_end:
        decq    %rdi
        xchg    %rdx, %rcx              /* swap source and dest   */
        jmp     .L_half_step

.L_done:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .p2align 5
.LC0:
        .double 0.125, 0.125, 0.125, 0.125

        .section .note.GNU-stack,"",@progbits
