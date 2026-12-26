/*  bicg.S  –  AVX2/FMA implementation of s = A^T r  and  q = A p
 *
 *  void bicg(long m, long n, const double *A, double *s,
 *            double *q, const double *p, const double *r);
 *
 *  Compile:  gcc -O3 -mavx2 -mfma -c bicg.S
 */

.text
.align 32
.globl bicg
.type  bicg, @function

bicg:
    /* ------------------------------------------------------------
     * 1.  Load 7th argument (r) from stack *before* any pushes.
     * ------------------------------------------------------------ */
    mov     8(%rsp), %r10             # r10 = r (base)

    /* ------------------------------------------------------------
     * 2.  Save callee-saved registers.
     * ------------------------------------------------------------ */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* ------------------------------------------------------------
     * 3.  Move arguments to callee-saved registers.
     *     rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p
     * ------------------------------------------------------------ */
    mov     %rdi, %r12                # r12 = m   (columns)
    mov     %rsi, %r13                # r13 = n   (rows)
    mov     %rdx, %r14                # r14 = A   (matrix base)
    mov     %rcx, %r15                # r15 = s   (output, length m)
    mov     %r8,  %rbx                # rbx = q   (output, length n)
    mov     %r9,  %rbp                # rbp = p   (input,  length m)

    /* ------------------------------------------------------------
     * 4.  Pre-compute constants.
     * ------------------------------------------------------------ */
    mov     %r12, %r9                 # r9 = m
    shl     $3, %r9                   # r9 = row_stride = m * 8  (bytes)

    mov     %r12, %r8                 # r8 = m
    shr     $2, %r8                   # r8 = vector_count = m / 4

    mov     %r14, %r11                # r11 = row_ptr = A

    /* ------------------------------------------------------------
     * 5.  Zero s[0..m-1]  (AVX2 vector stores, then scalar tail)
     * ------------------------------------------------------------ */
    vxorpd  %ymm0, %ymm0, %ymm0       # ymm0 = 0
    mov     %r8, %rcx                 # rcx = vector_count
    test    %rcx, %rcx
    jz      .Lzero_scalar
.Lzero_vector:
    vmovupd %ymm0, (%r15)
    add     $32, %r15
    dec     %rcx
    jnz     .Lzero_vector
.Lzero_scalar:
    mov     %r12, %rcx                # rcx = m
    and     $3, %rcx                  # rcx = m % 4
    jz      .Lzero_done
.Lzero_scalar_loop:
    vmovsd  %xmm0, (%r15)
    add     $8, %r15
    dec     %rcx
    jnz     .Lzero_scalar_loop
.Lzero_done:
    /* restore s_base: r15 advanced by m*8 bytes */
    mov     %r12, %rcx
    shl     $3, %rcx                  # rcx = m * 8
    sub     %rcx, %r15                # r15 = s_base

    /* ------------------------------------------------------------
     * 6.  Outer loop over rows  (i = 0 .. n-1)
     * ------------------------------------------------------------ */
    test    %r13, %r13
    jz      .Ldone

.Louter_loop:
    /* r10 = r_ptr (current r[i]), rbx = q_ptr (current q[i]),
       r11 = row_ptr (current row of A) */

    /* broadcast r[i] to ymm1 */
    vbroadcastsd (%r10), %ymm1

    /* zero dot-product accumulator */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* pointers for inner loop */
    mov     %r11, %rsi                # rsi = a_ptr
    mov     %rbp, %rdi                # rdi = p_ptr
    mov     %r15, %rcx                # rcx = s_ptr

    mov     %r8, %rdx                 # rdx = vector_count
    test    %rdx, %rdx
    jz      .Lscalar_loop

.Lvector_loop:
    /* load 4 doubles from A and p */
    vmovupd (%rsi), %ymm2             # ymm2 = A[j..j+3]
    vmovupd (%rdi), %ymm3             # ymm3 = p[j..j+3]

    /* dot-product accumulator: ymm0 += ymm2 * ymm3 */
    vfmadd231pd %ymm2, %ymm3, %ymm0

    /* s[j..j+3] += r[i] * A[j..j+3] */
    vmovupd (%rcx), %ymm4             # ymm4 = s[j..j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm4
    vmovupd %ymm4, (%rcx)

    add     $32, %rsi
    add     $32, %rdi
    add     $32, %rcx
    dec     %rdx
    jnz     .Lvector_loop

.Lscalar_loop:
    /* remainder: m % 4 elements */
    mov     %r12, %rdx
    and     $3, %rdx
    jz      .Lhreduce

1:
    vmovsd  (%rsi), %xmm2             # xmm2 = A[j]
    vmovsd  (%rdi), %xmm3             # xmm3 = p[j]
    vmulsd  %xmm3, %xmm2, %xmm4       # xmm4 = A[j]*p[j]
    vaddsd  %xmm4, %xmm0, %xmm0       # accumulate in low qword of ymm0

    vmovsd  (%rcx), %xmm4             # xmm4 = s[j]
    vmulsd  (%r10), %xmm2, %xmm5      # xmm5 = r[i]*A[j]
    vaddsd  %xmm5, %xmm4, %xmm4       # s[j] += r[i]*A[j]
    vmovsd  %xmm4, (%rcx)

    add     $8, %rsi
    add     $8, %rdi
    add     $8, %rcx
    dec     %rdx
    jnz     1b

.Lhreduce:
    /* horizontal sum of ymm0 -> scalar for q[i] */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx)

    /* advance to next row */
    add     %r9, %r11                 # row_ptr += row_stride
    add     $8, %r10                  # r_ptr   += 8
    add     $8, %rbx                  # q_ptr   += 8

    dec     %r13
    jnz     .Louter_loop

.Ldone:
    /* ------------------------------------------------------------
     * 7.  Restore callee-saved registers and return.
     * ------------------------------------------------------------ */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size bicg, .-bicg
