/* call-id: 865225 */
/* void bicg(long m, long n, const double *A, double *s, double *q,
             const double *p, const double *r)

   A : n x m, row-major, element (i,j) = A[i*m+j]
   s = A^T * r   (length m)
   q = A * p     (length n)

   Register allocation inside the function:
     rdi = m
     rsi = n
     rdx = pointer to start of current row of A (advanced by m each row)
     rcx = s
     r8  = q
     r9  = p
     r10 = r
     r11 = i (row index)
     rbx = copy of current row pointer
     rax = j (column index)
     r13 = m & -8
     r14 = m & -4
*/

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        /* 7th integer argument (r) lives on the stack:
           6 pushes (48) + return address (8) = 56 */
        movq    56(%rsp), %r10

        /* ---- s[0..m-1] = 0 ---- */
        vxorpd  %xmm0, %xmm0, %xmm0
        xorq    %rax, %rax
.Lzero:
        cmpq    %rdi, %rax
        jge     .Lzero_done
        vmovsd  %xmm0, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lzero
.Lzero_done:

        /* loop bounds for the vectorized parts */
        movq    %rdi, %r13
        andq    $-8, %r13               /* m & ~7 */
        movq    %rdi, %r14
        andq    $-4, %r14               /* m & ~3 */

        xorq    %r11, %r11              /* i = 0 */

/* ---------------------------- row loop ---------------------------- */
.Lrow:
        cmpq    %rsi, %r11
        jge     .Ldone

        vbroadcastsd (%r10,%r11,8), %ymm3       /* ymm3 = r[i] (x4) */
        vxorpd  %ymm2, %ymm2, %ymm2             /* q accumulator #1 */
        vxorpd  %ymm4, %ymm4, %ymm4             /* q accumulator #2 */

        movq    %rdx, %rbx                      /* current row base */
        xorq    %rax, %rax                      /* j = 0 */

        /* ---- 8 doubles per iteration ---- */
.Lv8:
        cmpq    %r13, %rax
        jge     .Lv8_done

        vmovupd (%rbx,%rax,8), %ymm0            /* A[i][j   .. j+3] */
        vmovupd 32(%rbx,%rax,8), %ymm5          /* A[i][j+4 .. j+7] */

        /* q[i] += A*p */
        vmulpd  (%r9,%rax,8), %ymm0, %ymm1
        vaddpd  %ymm1, %ymm2, %ymm2
        vmulpd  32(%r9,%rax,8), %ymm5, %ymm1
        vaddpd  %ymm1, %ymm4, %ymm4

        /* s[j] += A*r[i] */
        vmulpd  %ymm3, %ymm0, %ymm1
        vaddpd  (%rcx,%rax,8), %ymm1, %ymm1
        vmovupd %ymm1, (%rcx,%rax,8)
        vmulpd  %ymm3, %ymm5, %ymm1
        vaddpd  32(%rcx,%rax,8), %ymm1, %ymm1
        vmovupd %ymm1, 32(%rcx,%rax,8)

        addq    $8, %rax
        jmp     .Lv8
.Lv8_done:
        vaddpd  %ymm4, %ymm2, %ymm2

        /* ---- 4 doubles per iteration ---- */
.Lv4:
        cmpq    %r14, %rax
        jge     .Lv4_done

        vmovupd (%rbx,%rax,8), %ymm0
        vmulpd  (%r9,%rax,8), %ymm0, %ymm1
        vaddpd  %ymm1, %ymm2, %ymm2
        vmulpd  %ymm3, %ymm0, %ymm1
        vaddpd  (%rcx,%rax,8), %ymm1, %ymm1
        vmovupd %ymm1, (%rcx,%rax,8)

        addq    $4, %rax
        jmp     .Lv4
.Lv4_done:

        /* horizontal reduction of ymm2 into xmm2[0] */
        vextractf128 $1, %ymm2, %xmm0
        vaddpd  %xmm0, %xmm2, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2

        /* ---- scalar tail ---- */
.Ltail:
        cmpq    %rdi, %rax
        jge     .Ltail_done

        vmovsd  (%rbx,%rax,8), %xmm0
        vmulsd  (%r9,%rax,8), %xmm0, %xmm1
        vaddsd  %xmm1, %xmm2, %xmm2
        vmulsd  %xmm3, %xmm0, %xmm1
        vaddsd  (%rcx,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rcx,%rax,8)

        incq    %rax
        jmp     .Ltail
.Ltail_done:

        vmovsd  %xmm2, (%r8,%r11,8)             /* q[i] */

        leaq    (%rdx,%rdi,8), %rdx             /* next row */
        incq    %r11
        jmp     .Lrow

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
