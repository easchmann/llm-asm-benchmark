        .text
        .globl heat3d
        .type heat3d, @function

/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 * rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Registers:
 *   rdi = remaining half-steps (2*tsteps)
 *   rsi = n
 *   rdx / rcx = source / destination base (swapped every half-step)
 *   r8  = i, r9 = j, r10 = k
 *   r11 = end of vector part over k: 1 + ((n-2) & -4)
 *   r15 = 8*n*n (bytes per i-plane), recomputed per (i,j) since it is
 *         borrowed as scratch inside the k loops
 *   rax = source line (i,j,0); rbx = line i-1; rbp = line i+1
 *   r12 = line j-1; r13 = line j+1; r14 = destination line
 *   ymm15 = 0.125 broadcast; ymm0-ymm4 / xmm0-xmm4 temporaries
 */
heat3d:
        push %rbx
        push %rbp
        push %r12
        push %r13
        push %r14
        push %r15

        shl $1, %rdi                    /* 2*tsteps half-steps */

        mov %rsi, %r11                  /* r11 = 1 + ((n-2) & -4) */
        sub $2, %r11
        and $-4, %r11
        add $1, %r11

        vbroadcastsd .LC0(%rip), %ymm15 /* 0.125 */

.Lhs_loop:                              /* one half-step: rdx -> rcx */
        mov $1, %r8                     /* i = 1 */
.Li_loop:
        mov $1, %r9                     /* j = 1 */
.Lj_loop:
        /* r15 = 8*n*n */
        mov %rsi, %r15
        imul %rsi, %r15
        shl $3, %r15

        /* rax = &src[(i*n + j)*n] */
        mov %r8, %rax
        imul %rsi, %rax
        add %r9, %rax
        imul %rsi, %rax
        shl $3, %rax
        add %rdx, %rax                  /* source line (i, j, 0) */

        mov %rax, %r14                  /* destination line */
        sub %rdx, %r14
        add %rcx, %r14
        mov %rax, %rbx                  /* line i-1 */
        sub %r15, %rbx
        mov %rax, %rbp                  /* line i+1 */
        add %r15, %rbp
        mov %rsi, %r10                  /* 8*n */
        shl $3, %r10
        mov %rax, %r12                  /* line j-1 */
        sub %r10, %r12
        mov %rax, %r13                  /* line j+1 */
        add %r10, %r13

        mov $1, %r10                    /* k = 1 */

.Lvec_loop:
        cmp %r11, %r10
        jae .Lvec_done
        /* c and 2*c */
        vmovupd (%rax,%r10,8), %ymm0
        vaddpd %ymm0, %ymm0, %ymm2
        /* d_i = A[i+1] - 2c + A[i-1] */
        vmovupd (%rbp,%r10,8), %ymm1
        vsubpd %ymm2, %ymm1, %ymm1
        vaddpd (%rbx,%r10,8), %ymm1, %ymm1
        /* d_j = A[j+1] - 2c + A[j-1] */
        vmovupd (%r13,%r10,8), %ymm3
        vsubpd %ymm2, %ymm3, %ymm3
        vaddpd (%r12,%r10,8), %ymm3, %ymm3
        /* d_k = A[k+1] - 2c + A[k-1] */
        vmovupd 8(%rax,%r10,8), %ymm4
        vsubpd %ymm2, %ymm4, %ymm4
        vaddpd -8(%rax,%r10,8), %ymm4, %ymm4
        /* result = c + 0.125*d_i + 0.125*d_j + 0.125*d_k */
        vmulpd %ymm15, %ymm1, %ymm1
        vaddpd %ymm0, %ymm1, %ymm1
        vmulpd %ymm15, %ymm3, %ymm3
        vaddpd %ymm3, %ymm1, %ymm1
        vmulpd %ymm15, %ymm4, %ymm4
        vaddpd %ymm4, %ymm1, %ymm1
        vmovupd %ymm1, (%r14,%r10,8)
        add $4, %r10
        jmp .Lvec_loop

.Lvec_done:
        lea -1(%rsi), %r15              /* scalar bound n-1; r15 free here */
.Lscl_loop:
        cmp %r15, %r10
        jae .Lscl_done
        vmovsd (%rax,%r10,8), %xmm0     /* c */
        vaddsd %xmm0, %xmm0, %xmm1      /* 2c */
        /* d_i */
        vmovsd (%rbp,%r10,8), %xmm2
        vsubsd %xmm1, %xmm2, %xmm2
        vaddsd (%rbx,%r10,8), %xmm2, %xmm2
        /* d_j */
        vmovsd (%r13,%r10,8), %xmm3
        vsubsd %xmm1, %xmm3, %xmm3
        vaddsd (%r12,%r10,8), %xmm3, %xmm3
        /* d_k */
        vmovsd 8(%rax,%r10,8), %xmm4
        vsubsd %xmm1, %xmm4, %xmm4
        vaddsd -8(%rax,%r10,8), %xmm4, %xmm4
        /* result = c + 0.125*d_i + 0.125*d_j + 0.125*d_k */
        vmulsd %xmm15, %xmm2, %xmm2
        vaddsd %xmm0, %xmm2, %xmm2
        vmulsd %xmm15, %xmm3, %xmm3
        vaddsd %xmm3, %xmm2, %xmm2
        vmulsd %xmm15, %xmm4, %xmm4
        vaddsd %xmm4, %xmm2, %xmm2
        vmovsd %xmm2, (%r14,%r10,8)
        inc %r10
        jmp .Lscl_loop
.Lscl_done:
        inc %r9
        mov %rsi, %rax                  /* j < n-1 ? */
        dec %rax
        cmp %rax, %r9
        jb .Lj_loop
        inc %r8                         /* i < n-1 ? */
        mov %rsi, %rax
        dec %rax
        cmp %rax, %r8
        jb .Li_loop

        xchg %rdx, %rcx                 /* swap source and destination */
        dec %rdi
        jnz .Lhs_loop

        vzeroupper
        pop %r15
        pop %r14
        pop %r13
        pop %r12
        pop %rbp
        pop %rbx
        ret

        .section .rodata
        .align 32
.LC0:
        .double 0.125
