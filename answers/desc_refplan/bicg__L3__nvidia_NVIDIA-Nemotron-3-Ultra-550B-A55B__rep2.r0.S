/*  bicg.S  –  BiCG kernel: s = A^T * r,  q = A * p
 *
 *  void bicg(long m, long n, const double *A,
 *            double *s, double *q, const double *p, const double *r)
 *
 *  A is n × m row-major.  s,p length m.  q,r length n.
 *  No aliasing.  m,n ≥ 1.
 *
 *  Build:  gcc -O3 -mavx2 -c bicg.S
 */

#include <asm/asm.h>          /* for ENTRY/END if available */

.text
.global bicg
.type   bicg, @function
bicg:
    /* ------------------------------------------------------------
     *  Argument register mapping (System V AMD64 ABI)
     * ------------------------------------------------------------
     *  rdi = m
     *  rsi = n
     *  rdx = A
     *  rcx = s
     *  r8  = q
     *  r9  = p
     *  [rsp+8] = r   (7th argument)
     * ---------------------------------------------------------- */
    mov     8(%rsp), %r10          /* r10 = r */

    /* r11 = m rounded down to a multiple of 4 */
    mov     %rdi, %r11
    and     $-4, %r11

    /* ------------------------------------------------------------
     *  1.  Clear s[0..m-1] to 0.0
     * ---------------------------------------------------------- */
    vxorpd  %ymm0, %ymm0, %ymm0    /* ymm0 = 4×0.0 */
    xor     %rax, %rax             /* j = 0 */

    test    %r11, %r11
    jz      2f                     /* skip vector part if m < 4 */

    .p2align 4
1:  vmovupd %ymm0, (%rcx,%rax,8)   /* store 4 zeros */
    add     $4, %rax
    cmp     %r11, %rax
    jb      1b

2:  cmp     %rdi, %rax             /* scalar tail */
    jge     3f
    .p2align 4
1:  vmovsd  %xmm0, (%rcx,%rax,8)
    add     $1, %rax
    cmp     %rdi, %rax
    jl      1b

    /* ------------------------------------------------------------
     *  2.  Main row loop: for each i in 0..n-1
     *      q[i] = Σ_j A[i,j]*p[j]
     *      s[j] += A[i,j]*r[i]
     * ---------------------------------------------------------- */
3:  test    %rsi, %rsi
    jz      done                   /* n == 0 (should not happen per spec) */

row_loop:
    vxorpd  %ymm2, %ymm2, %ymm2    /* ymm2 = dot-product accumulator (4 lanes) */

    /* broadcast r[i] to all 4 lanes of ymm3, keep scalar copy in xmm4 */
    vbroadcastsd (%r10), %ymm3
    vmovsd      %xmm3, %xmm4       /* xmm4 = r[i] (scalar) */

    /* ----- vector part: j = 0 .. r11-1 step 4 ------------------- */
    xor     %rax, %rax
    test    %r11, %r11
    jz      scalar_part

vector_loop:
    vmovupd (%rdx,%rax,8), %ymm4           /* A[i, j..j+3] */
    vmovupd (%r9,%rax,8),  %ymm5           /* p[j..j+3]    */

    vmulpd  %ymm5, %ymm4, %ymm5            /* ymm5 = A * p   */
    vaddpd  %ymm5, %ymm2, %ymm2            /* ymm2 += A*p    */

    vmulpd  %ymm3, %ymm4, %ymm5            /* ymm5 = A * r[i] */
    vaddpd  (%rcx,%rax,8), %ymm5, %ymm5    /* s[j..j+3] += A*r[i] */
    vmovupd %ymm5, (%rcx,%rax,8)

    add     $4, %rax
    cmp     %r11, %rax
    jb      vector_loop

    /* ----- reduce ymm2 (4 partial sums) to scalar in xmm2 ------- */
scalar_part:
    vextractf128 $1, %ymm2, %xmm3          /* high 128 bits */
    vaddpd       %xmm3, %xmm2, %xmm2       /* add high to low */
    vhaddpd      %xmm2, %xmm2, %xmm2       /* horizontal add: xmm2[0] = sum of all 4 */

    /* ----- scalar tail: j = r11 .. m-1 -------------------------- */
    cmp     %rdi, %rax
    jge     store_q

    .p2align 4
1:  vmovsd  (%rdx,%rax,8), %xmm5           /* A[i,j] */
    vmovsd  (%r9,%rax,8),  %xmm6           /* p[j]   */
    vmulsd  %xmm6, %xmm5, %xmm5            /* A*p    */
    vaddsd  %xmm5, %xmm2, %xmm2            /* accumulate q[i] */

    vmovsd  (%rdx,%rax,8), %xmm5           /* reload A[i,j] */
    vmulsd  %xmm4, %xmm5, %xmm5            /* A * r[i] */
    vaddsd  (%rcx,%rax,8), %xmm5, %xmm5    /* s[j] += A*r[i] */
    vmovsd  %xmm5, (%rcx,%rax,8)

    add     $1, %rax
    cmp     %rdi, %rax
    jl      1b

    /* ----- store q[i] ------------------------------------------- */
store_q:
    vmovsd  %xmm2, (%r8)                   /* q[i] = dot product */

    /* ----- advance pointers to next row ------------------------- */
    lea     (%rdx,%rdi,8), %rdx            /* A += m * sizeof(double) */
    add     $8, %r10                       /* r += 1 */
    add     $8, %r8                        /* q += 1 */
    dec     %rsi
    jnz     row_loop

done:
    vzeroupper
    ret

.size   bicg, .-bicg
