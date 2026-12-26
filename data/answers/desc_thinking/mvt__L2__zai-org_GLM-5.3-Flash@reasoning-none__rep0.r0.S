/* ------------------------------------------------------------------ */
/* void mvt(long n, double *x1, double *x2, const double *y_1,        */
/*          const double *y_2, const double *A)                       */
/*                                                                    */
/*   x1[i] += sum_j A[i*n+j] * y_1[j]        (x1 = x1 + A  * y_1)     */
/*   x2[j] += sum_i A[i*n+j] * y_2[i]        (x2 = x2 + A^T* y_2)     */
/*                                                                    */
/* System V AMD64:  rdi=n  rsi=x1  rdx=x2  rcx=y_1  r8=y_2  r9=A       */
/* GNU as, AT&T syntax, leaf function. Uses AVX/AVX2, no AVX-512,     */
/* no FMA.  All vector loads/stores use vmovupd, all scalar accesses  */
/* use vmovsd, so no alignment is assumed for any array.              */
/* ------------------------------------------------------------------ */

        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 4
mvt:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rsi, %rbx              # rbx = x1
        mov     %rdx, %rbp              # rbp = x2
        mov     %rcx, %r12              # r12 = y_1
        mov     %r8,  %r13              # r13 = y_2
        mov     %r9,  %r14              # r14 = A

        shl     $3, %rdi                # rdi = 8*n  (bytes per row of A)
        mov     %rdi, %rsi
        and     $-32, %rsi              # rsi = 8*n4,  n4 = n & ~3 (vector part, bytes)
        mov     %rsi, %r15
        and     $-64, %r15              # r15 = part handled by 2-chunk pair loop (bytes)

/* ================= pass 1: x1[i] += sum_j A[i][j]*y_1[j] ============ */
        mov     %r14, %r9               # r9 = current row of A
        lea     (%rbx,%rdi), %rcx       # rcx = one past x1
.Lrow1:
        vxorpd  %ymm1, %ymm1, %ymm1     # ymm1 = acc0 (partial products)
        vxorpd  %ymm2, %ymm2, %ymm2     # ymm2 = acc1 (independent chain)
        vxorpd  %xmm3, %xmm3, %xmm3     # xmm3 = scalar accumulator for tail elems
        mov     %r12, %r10              # r10 = running pointer into y_1
        mov     %r9,  %r11              # r11 = running pointer into A row
        lea     (%r9,%rsi), %rdx        # rdx = row + 8*n4   (end of vector part)
        lea     (%r9,%r15), %rax        # rax = row + end of chunk pairs
        lea     (%r9,%rdi), %r8         # r8 = row + 8*n     (row end)

        cmp     %rax, %r11
        jae     .Lone1
.Lpair1:                                # two 4-wide chunks per iteration
        vmovupd 0(%r11), %ymm0          # A[i][j   .. j+3]
        vmovupd 0(%r10), %ymm4          # y_1[j    .. j+3]
        vmulpd  %ymm4, %ymm0, %ymm0
        vmovupd 32(%r11), %ymm5         # A[i][j+4 .. j+7]
        vmovupd 32(%r10), %ymm6
        vmulpd  %ymm6, %ymm5, %ymm5
        vaddpd  %ymm0, %ymm1, %ymm1     # acc0 += A*y_1
        vaddpd  %ymm5, %ymm2, %ymm2     # acc1 += A*y_1
        add     $64, %r11
        add     $64, %r10
        cmp     %rax, %r11
        jb      .Lpair1
.Lone1:                                 # one possibly leftover 4-wide chunk
        cmp     %rdx, %r11
        jae     .Ltail1
        vmovupd 0(%r11), %ymm0
        vmovupd 0(%r10), %ymm4
        vmulpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm1, %ymm1
        add     $32, %r11
        add     $32, %r10
.Ltail1:                                # 0..3 remaining elements, scalar
        cmp     %r8, %r11
        jae     .Lmerge1
        vmovsd  0(%r11), %xmm0          # A[i][j]
        vmovsd  0(%r10), %xmm4          # y_1[j]
        vmulsd  %xmm4, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm3, %xmm3
        add     $8, %r11
        add     $8, %r10
        jmp     .Ltail1
.Lmerge1:                               # x1[i] = x1[i] + horizontal sum(accs)
        vaddpd  %ymm2, %ymm1, %ymm1
        vextractf128 $1, %ymm1, %xmm0
        vaddpd  %xmm0, %xmm1, %xmm0     # {s0+s2, s1+s3}
        vhaddpd %xmm0, %xmm0, %xmm0     # both lanes = grand total
        vaddsd  %xmm3, %xmm0, %xmm0     # add scalar tail sum
        vmovsd  0(%rbx), %xmm4          # x1[i] (add to initial value)
        vaddsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%rbx)

        add     $8, %rbx                # next x1 element
        add     %rdi, %r9               # next A row
        cmp     %rcx, %rbx
        jb      .Lrow1

/* ================= pass 2: x2[j] += sum_i A[i][j]*y_2[i] ============ */
/* Rows of A are walked sequentially (unit stride), each row scales    */
/* a full pass over x2 by the scalar y_2[i].                           */
        mov     %r14, %r9               # r9 = current row of A
        mov     %r13, %r8               # r8 = running pointer into y_2
        lea     (%r13,%rdi), %rcx       # rcx = one past y_2
.Lrow2:
        vbroadcastsd 0(%r8), %ymm4      # y_2[i] in all lanes
        vmovsd  0(%r8), %xmm5           # y_2[i] as scalar (for tail loop)
        mov     %r9,  %r11              # r11 = running pointer into A row
        mov     %rbp, %r10              # r10 = running pointer into x2
        lea     (%r9,%rsi), %rdx        # rdx = row + 8*n4   (end of vector part)
        lea     (%r9,%rdi), %rax        # rax = row end
        cmp     %rdx, %r11
        jae     .Ltail2
.Lvec2:
        vmovupd 0(%r10), %ymm0          # x2[j .. j+3]
        vmovupd 0(%r11), %ymm1          # A[i][j .. j+3]
        vmulpd  %ymm4, %ymm1, %ymm1     # A[i][j..j+3] * y_2[i]
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, 0(%r10)          # x2[j..j+3] += ...
        add     $32, %r11
        add     $32, %r10
        cmp     %rdx, %r11
        jb      .Lvec2
.Ltail2:                                # 0..3 remaining elements, scalar
        cmp     %rax, %r11
        jae     .Lnext2
        vmovsd  0(%r11), %xmm0          # A[i][j]
        vmulsd  %xmm5, %xmm0, %xmm0
        vmovsd  0(%r10), %xmm1          # x2[j] (add to current value)
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, 0(%r10)
        add     $8, %r11
        add     $8, %r10
        jmp     .Ltail2
.Lnext2:
        add     %rdi, %r9               # next A row
        add     $8, %r8                 # next y_2 element
        cmp     %rcx, %r8
        jb      .Lrow2

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   mvt, .-mvt
        .section .note.GNU-stack,"",@progbits
