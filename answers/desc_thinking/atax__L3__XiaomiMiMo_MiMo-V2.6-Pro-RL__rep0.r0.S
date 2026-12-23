/* atax(m, n, A, x, y, tmp)
 *
 *   tmp[i] = sum_j A[i*n+j]*x[j]           (i = 0..m-1)
 *   y[j]   = sum_i A[i*n+j]*tmp[i]         (j = 0..n-1)
 *
 * System V ABI: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
 * All SIMD code uses AVX (256-bit) instructions only.
 */

    .text
    .globl atax
    .type atax, @function
atax:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r15

    /* Register map (fixed, never clobbered):
     *   rbx = m,  rsi = n,  rdx = A base,  rcx = x base,
     *   r8  = y base,  r9 = tmp base
     * Running pointers / scratch:
     *   r12 = current A row,  r13 = tmp pointer,
     *   rdi = row counter,   r10/r11/rax/r15 = scratch
     */
    movq    %rdi, %rbx

    /* ------------------ zero out y ------------------ */
    movq    %r8,  %r15
    movq    %rsi, %r11
    vxorpd  %ymm0, %ymm0, %ymm0
.Lzero_vec:
    cmpq    $4, %r11
    jl      .Lzero_tail
.Lzero_vec_loop:
    vmovupd %ymm0, (%r15)
    addq    $32, %r15
    subq    $4, %r11
    cmpq    $4, %r11
    jge     .Lzero_vec_loop
.Lzero_tail:
    testq   %r11, %r11
    jz      .Lzero_done
.Lzero_tail_loop:
    vmovsd  %xmm0, (%r15)
    addq    $8, %r15
    decq    %r11
    jnz     .Lzero_tail_loop
.Lzero_done:

    /* ------------- tmp[i] = dot(A row i, x) ------------- */
    movq    %rdx, %r12              /* A row pointer  */
    movq    %r9,  %r13              /* tmp write ptr  */
    movq    %rbx, %rdi              /* rows left = m  */

.Lrow1:
    vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator 0  */
    vxorpd  %ymm1, %ymm1, %ymm1     /* accumulator 1  */
    movq    %r12, %r10              /* A row cursor   */
    movq    %rcx, %rax              /* x cursor       */
    movq    %rsi, %r11              /* cols left = n  */

    cmpq    $8, %r11
    jl      .Ldot_vec4
.Ldot_vec8:
    vmovupd (%r10), %ymm2
    vmovupd 32(%r10), %ymm3
    vmovupd (%rax), %ymm4
    vmovupd 32(%rax), %ymm5
    vmulpd  %ymm4, %ymm2, %ymm2
    vmulpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $64, %r10
    addq    $64, %rax
    subq    $8, %r11
    cmpq    $8, %r11
    jge     .Ldot_vec8
.Ldot_vec4:
    cmpq    $4, %r11
    jl      .Ldot_sca
    vmovupd (%r10), %ymm2
    vmovupd (%rax), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %r10
    addq    $32, %rax
    subq    $4, %r11
.Ldot_sca:
    testq   %r11, %r11
    jz      .Ldot_red
.Ldot_sca_loop:
    vmovsd  (%r10), %xmm2
    vmovsd  (%rax), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %r10
    addq    $8, %rax
    decq    %r11
    jnz     .Ldot_sca_loop
.Ldot_red:
    vaddpd      %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0
    vpermilpd   $1, %xmm0, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0
    vmovsd      %xmm0, (%r13)

    leaq    (%r12, %rsi, 8), %r12   /* next A row     */
    addq    $8, %r13                /* tmp++          */
    decq    %rdi
    jnz     .Lrow1

    /* ------- y[j] += A[i,j]*tmp[i]  (all rows) ------- */
    movq    %rdx, %r12              /* A row pointer  */
    movq    %r9,  %r13              /* tmp read ptr   */
    movq    %rbx, %rdi              /* rows left = m  */

.Lrow2:
    vbroadcastsd (%r13), %ymm7      /* ymm7 = tmp[i]  */
    movq    %r8,  %r15              /* y cursor       */
    movq    %r12, %r10              /* A row cursor   */
    movq    %rsi, %r11              /* cols left = n  */

    cmpq    $8, %r11
    jl      .Lax_vec4
.Lax_vec8:
    vmovupd (%r10), %ymm0
    vmovupd 32(%r10), %ymm1
    vmovupd (%r15), %ymm2
    vmovupd 32(%r15), %ymm3
    vmulpd  %ymm7, %ymm0, %ymm0
    vmulpd  %ymm7, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm2, (%r15)
    vmovupd %ymm3, 32(%r15)
    addq    $64, %r10
    addq    $64, %r15
    subq    $8, %r11
    cmpq    $8, %r11
    jge     .Lax_vec8
.Lax_vec4:
    cmpq    $4, %r11
    jl      .Lax_sca
    vmovupd (%r10), %ymm0
    vmovupd (%r15), %ymm1
    vmulpd  %ymm7, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r15)
    addq    $32, %r10
    addq    $32, %r15
    subq    $4, %r11
.Lax_sca:
    testq   %r11, %r11
    jz      .Lax_next
.Lax_sca_loop:
    vmovsd  (%r10), %xmm0
    vmovsd  (%r15), %xmm1
    vmulsd  %xmm7, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r15)
    addq    $8, %r10
    addq    $8, %r15
    decq    %r11
    jnz     .Lax_sca_loop
.Lax_next:
    leaq    (%r12, %rsi, 8), %r12   /* next A row     */
    addq    $8, %r13                /* tmp++          */
    decq    %rdi
    jnz     .Lrow2

    vzeroupper

    popq    %r15
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
