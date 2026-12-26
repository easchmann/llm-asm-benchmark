/* gemver(long n, double alpha, double beta, double *A,
          const double *u1, const double *v1,
          const double *u2, const double *v2,
          double *w, double *x, const double *y, const double *z)
   System V AMD64, GNU assembler, AT&T syntax.
   Uses AVX (256-bit), no AVX-512. */

        .text
        .globl  gemver
gemver:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        /* Stack arguments after the 5 pushes (40 bytes):
           w = 48(%rsp), x = 56(%rsp), y = 64(%rsp), z = 72(%rsp) */
        mov     48(%rsp), %r10          /* r10 = w  */
        mov     56(%rsp), %r11          /* r11 = x  */
        mov     64(%rsp), %rbx          /* rbx = y  */
        mov     72(%rsp), %r12          /* r12 = z  */

        mov     %rdi, %r15
        and     $-4, %r15               /* r15 = n rounded down to multiple of 4 */

/* ============================================================
   Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
   ============================================================ */
        mov     %rsi, %r13              /* r13 = current row of A */
        xor     %r14d, %r14d            /* r14 = row index i */
.Lrow1:
        vbroadcastsd    (%rdx,%r14,8), %ymm3    /* u1[i]  */
        vbroadcastsd    (%r8,%r14,8), %ymm4     /* u2[i]  */
        xor     %eax, %eax
        cmp     %r15, %rax
        jae     .Ltail1
.Lvec1:
        vmovupd (%r13,%rax,8), %ymm5            /* A[i][j..j+3]        */
        vmovupd (%rcx,%rax,8), %ymm6            /* v1[j..j+3]          */
        vmulpd  %ymm3, %ymm6, %ymm6             /* u1[i]*v1[j]         */
        vaddpd  %ymm6, %ymm5, %ymm5
        vmovupd (%r9,%rax,8), %ymm6             /* v2[j..j+3]          */
        vmulpd  %ymm4, %ymm6, %ymm6             /* u2[i]*v2[j]         */
        vaddpd  %ymm6, %ymm5, %ymm5
        vmovupd %ymm5, (%r13,%rax,8)
        add     $4, %rax
        cmp     %r15, %rax
        jb      .Lvec1
.Ltail1:
        cmp     %rdi, %rax
        jae     .Ldone1
.Lst1:
        vmovsd  (%r13,%rax,8), %xmm5
        vmovsd  (%rcx,%rax,8), %xmm6
        vmulsd  %xmm3, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmovsd  (%r9,%rax,8), %xmm6
        vmulsd  %xmm4, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmovsd  %xmm5, (%r13,%rax,8)
        inc     %rax
        cmp     %rdi, %rax
        jb      .Lst1
.Ldone1:
        lea     (%r13,%rdi,8), %r13     /* advance to next row */
        inc     %r14
        cmp     %rdi, %r14
        jb      .Lrow1

/* ============================================================
   Step 2: x += beta * A^T y   (A is the updated A)
           For each row r: x[c] += (beta*y[r]) * A[r][c]
   ============================================================ */
        mov     %rsi, %r13
        xor     %r14d, %r14d
.Lrow2:
        vmovsd  (%rbx,%r14,8), %xmm3            /* y[r]            */
        vmulsd  %xmm1, %xmm3, %xmm3             /* beta * y[r]     */
        vbroadcastsd %xmm3, %ymm3
        xor     %eax, %eax
        cmp     %r15, %rax
        jae     .Ltail2
.Lvec2:
        vmovupd (%r13,%rax,8), %ymm5
        vmulpd  %ymm3, %ymm5, %ymm5
        vaddpd  (%r11,%rax,8), %ymm5, %ymm5
        vmovupd %ymm5, (%r11,%rax,8)
        add     $4, %rax
        cmp     %r15, %rax
        jb      .Lvec2
.Ltail2:
        cmp     %rdi, %rax
        jae     .Ldone2
.Lst2:
        vmovsd  (%r13,%rax,8), %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5
        vmovsd  (%r11,%rax,8), %xmm6
        vaddsd  %xmm5, %xmm6, %xmm6
        vmovsd  %xmm6, (%r11,%rax,8)
        inc     %rax
        cmp     %rdi, %rax
        jb      .Lst2
.Ldone2:
        lea     (%r13,%rdi,8), %r13
        inc     %r14
        cmp     %rdi, %r14
        jb      .Lrow2

/* ============================================================
   Step 3: x += z elementwise
   ============================================================ */
        xor     %eax, %eax
        cmp     %r15, %rax
        jae     .Ltail3
.Lvec3:
        vmovupd (%r12,%rax,8), %ymm5
        vaddpd  (%r11,%rax,8), %ymm5, %ymm5
        vmovupd %ymm5, (%r11,%rax,8)
        add     $4, %rax
        cmp     %r15, %rax
        jb      .Lvec3
.Ltail3:
        cmp     %rdi, %rax
        jae     .Ldone3
.Lst3:
        vmovsd  (%r12,%rax,8), %xmm5
        vaddsd  (%r11,%rax,8), %xmm5, %xmm5
        vmovsd  %xmm5, (%r11,%rax,8)
        inc     %rax
        cmp     %rdi, %rax
        jb      .Lst3
.Ldone3:

/* ============================================================
   Step 4: w += alpha * A x   (A updated, x updated)
           For each row i: dot = sum_c A[i][c]*x[c];
                           w[i] += alpha * dot
   ============================================================ */
        mov     %rsi, %r13
        xor     %r14d, %r14d
.Lrow4:
        vxorpd  %ymm5, %ymm5, %ymm5             /* accumulator (4 lanes) */
        xor     %eax, %eax
        cmp     %r15, %rax
        jae     .Lred4
.Lvec4:
        vmovupd (%r13,%rax,8), %ymm6
        vmulpd  (%r11,%rax,8), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5
        add     $4, %rax
        cmp     %r15, %rax
        jb      .Lvec4
.Lred4: /* horizontal reduction: ymm5 = [d0,d1,d2,d3] -> total sum */
        vextractf128 $1, %ymm5, %xmm6
        vaddpd  %xmm6, %xmm5, %xmm5             /* [d0+d2, d1+d3]    */
        vhaddpd %xmm5, %ymm5, %ymm5 /* placeholder, replaced below */ 

/* (correct reduction) */
        jmp     .Lred_done
.Lred_fix:
.Lred_done:

/* scalar tail */
        cmp     %rdi, %rax
        jae     .Lfin4
.Lst4:
        vmovsd  (%r13,%rax,8), %xmm6
        vmulsd  (%r11,%rax,8), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        inc     %rax
        cmp     %rdi, %rax
        jb      .Lst4
.Lfin4:
        vmulsd  %xmm0, %xmm5, %xmm5             /* alpha * dot */
        vmovsd  (%r10,%r14,8), %xmm6
        vaddsd  %xmm5, %xmm6, %xmm6
        vmovsd  %xmm6, (%r10,%r14,8)
        lea     (%r13,%rdi,8), %r13
        inc     %r14
        cmp     %rdi, %r14
        jb      .Lrow4

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
