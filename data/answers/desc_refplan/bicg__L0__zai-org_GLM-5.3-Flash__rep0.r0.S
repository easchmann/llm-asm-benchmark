# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# System V x86-64:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, stack[8(%rsp)] = r
#
# Register usage (all caller-saved):
#   rdx : pointer to the current row of A (advances by 8*m per row)
#   rsi : remaining row count
#   r10 : pointer to r[] (advances 8 bytes per row)
#   r8  : pointer to q[]   (advances 8 bytes per row)
#   r11 : m & -4  (vector loop bound)
#   rax : column index j
#   ymm2: dot-product accumulator for q[i]
#   ymm3: r[i] broadcast to all lanes
#   ymm0, ymm1, xmm1, xmm2: temporaries

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        /* seventh argument: r[] */
        movq    8(%rsp), %r10

        /* r11 = m & -4 */
        movq    %rdi, %r11
        andq    $-4, %r11

        /* ---- clear s[0..m-1] (contents are undefined on entry) ---- */
        xorl    %eax, %eax
        vxorpd  %ymm0, %ymm0, %ymm0
.Lclear_vec:
        cmpq    %r11, %rax
        jae     .Lclear_tail
        vmovups %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lclear_vec
.Lclear_tail:
        cmpq    %rdi, %rax
        jae     .Lclear_done
        vmovsd  %xmm0, (%rcx,%rax,8)
        addq    $1, %rax
        jmp     .Lclear_tail
.Lclear_done:

        /* ---- main loop over rows i = 0 .. n-1 ---- */
        testq   %rsi, %rsi
        jz      .Lend
.Lrow:
        /* r[i] -> all lanes of ymm3 */
        vbroadcastsd    (%r10), %ymm3

        /* q[i] accumulator = 0 */
        vxorpd  %ymm2, %ymm2, %ymm2

        xorl    %eax, %eax

.Lvec:  /* vector part: 4 columns at a time */
        cmpq    %r11, %rax
        jae     .Lreduce
        vmovupd (%rdx,%rax,8), %ymm0     /* A[i][j..j+3]           */
        vmulpd  (%r9,%rax,8), %ymm0, %ymm1   /* A*p[j..j+3]        */
        vaddpd  %ymm1, %ymm2, %ymm2          /* q acc += A*p       */
        vmulpd  %ymm3, %ymm0, %ymm1          /* A*r[i]             */
        vaddpd  (%rcx,%rax,8), %ymm1, %ymm1  /* s += A*r[i]        */
        vmovups %ymm1, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lvec

.Lreduce:
        /* horizontal sum of ymm2 -> xmm0 (scalar q[i] so far) */
        vextractf128 $1, %ymm2, %xmm0
        vaddpd  %xmm0, %xmm2, %xmm0
        vpermilpd $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

.Lscal: /* scalar part: remaining columns (m % 4) */
        cmpq    %rdi, %rax
        jae     .Lrowdone
        vmovsd  (%rdx,%rax,8), %xmm1        /* a = A[i][j]        */
        vmulsd  (%r9,%rax,8), %xmm1, %xmm1  /* a *= p[j]          */
        vaddsd  %xmm1, %xmm0, %xmm0         /* q[i] += a*p[j]     */
        vmulsd  %xmm3, %xmm1, %xmm2         /* A[i][j] * r[i]...  */
        /* note: after the multiply above xmm1 holds A[i][j]*p[j];
           recompute A[i][j]*r[i] from the (unmodified) broadcast: */
        movsd   (%rdx,%rax,8), %xmm2
        mulsd   %xmm3, %xmm2                /* a_r = A[i][j]*r[i] */
        vaddsd  (%rcx,%rax,8), %xmm2, %xmm2 /* s[j] += a_r        */
        vmovsd  %xmm2, (%rcx,%rax,8)
        addq    $1, %rax
        jmp     .Lscal

.Lrowdone:
        /* store q[i] */
        vmovsd  %xmm0, (%r8)

        /* advance: row pointer += 8*m, r += 8, q += 8, row count-- */
        leaq    (%rdx,%rdi,8), %rdx
        addq    $8, %r10
        addq    $8, %r8
        subq    $1, %rsi
        jnz     .Lrow

.Lend:
        vzeroupper
        ret
        .size   bicg, .-bicg
