/* call-id: 974400 */
/* y = M * x, M in CSR format
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * rdi = nrows
 * rsi = ncols            (not needed)
 * rdx = rowptr
 * rcx = col
 * r8  = val
 * r9  = x
 * 8(%rsp) = y            (at function entry)
 */

        .text
        .globl  spmv
        .type   spmv,@function
spmv:
        push    %rbx
        push    %rbp
        mov     24(%rsp), %r10          /* y */

        test    %rdi, %rdi
        jle     .Ldone

        xor     %r11, %r11              /* i = 0 */

        .p2align 4
.Lrow:
        mov     (%rdx,%r11,8), %rax     /* start = rowptr[i]   */
        mov     8(%rdx,%r11,8), %rbx    /* end   = rowptr[i+1] */

        vxorpd  %xmm0, %xmm0, %xmm0     /* vector accumulator (zeroes full ymm0) */
        vxorpd  %xmm5, %xmm5, %xmm5     /* scalar accumulator */

        sub     %rax, %rbx              /* n = end - start */
        jle     .Lstore                 /* empty (or malformed) row -> y[i] = 0 */

        lea     (%rcx,%rax,8), %rsi     /* colp = col + start */
        lea     (%r8,%rax,8), %rax      /* valp = val + start */

        cmp     $4, %rbx
        jl      .Ltail

        .p2align 4
.Lv4:
        vmovdqu (%rsi), %ymm1                   /* 4 column indices (64-bit)  */
        vpcmpeqd %ymm3, %ymm3, %ymm3            /* gather mask = all ones     */
        vxorpd  %ymm2, %ymm2, %ymm2
        vgatherqpd %ymm3, (%r9,%ymm1,8), %ymm2  /* ymm2 = x[c0..c3]           */
        vmovupd (%rax), %ymm4                   /* 4 values                   */
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        add     $32, %rsi
        add     $32, %rax
        sub     $4, %rbx
        cmp     $4, %rbx
        jge     .Lv4

.Ltail:
        test    %rbx, %rbx
        jle     .Lreduce

        .p2align 4
.Ltailloop:
        mov     (%rsi), %rbp                    /* column index */
        vmovsd  (%r9,%rbp,8), %xmm2             /* x[col]       */
        vmulsd  (%rax), %xmm2, %xmm2            /* * val        */
        vaddsd  %xmm2, %xmm5, %xmm5
        add     $8, %rsi
        add     $8, %rax
        dec     %rbx
        jg      .Ltailloop

.Lreduce:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm5, %xmm0, %xmm0

.Lstore:
        vmovsd  %xmm0, (%r10,%r11,8)
        inc     %r11
        cmp     %rdi, %r11
        jl      .Lrow

.Ldone:
        vzeroupper
        pop     %rbp
        pop     %rbx
        ret

        .size   spmv, .-spmv
        .section .note.GNU-stack,"",@progbits
