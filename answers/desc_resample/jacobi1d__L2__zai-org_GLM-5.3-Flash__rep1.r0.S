/* jacobi1d: 3-point Jacobi stencil, two half-steps per time step:
   B[i] = (A[i-1]+A[i]+A[i+1])/3, then A[i] = (B[i-1]+B[i]+B[i+1])/3
   for 1 <= i <= n-2. Boundaries A[0], A[n-1], B[0], B[n-1] untouched.
   GNU AS, AT&T syntax, System V AMD64. Uses AVX (256-bit) for the
   main loops and scalar AVX for the remainder. No AVX-512, no calls. */

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

/* void jacobi1d(long tsteps, long n, double *A, double *B)
   rdi = tsteps, rsi = n, rdx = A, rcx = B                       */
jacobi1d:
    lea     (%rdi,%rdi), %rdi        /* rdi = 2*tsteps (two passes/step) */
    mov     %rdx, %r8                /* r8 = A  (src of first pass)      */
    mov     %rcx, %r9                /* r9 = B  (dst of first pass)      */

    /* Interior length m = n - 2 */
    sub     $2, %rsi                 /* rsi = m                          */
    mov     %rsi, %rdx
    and     $3, %rdx                 /* rdx = m & 3 (scalar remainder)   */
    mov     %rdx, %r10               /* r10 = remainder count            */
    shr     $2, %rsi                 /* rsi = m >> 2 (vector chunks)     */
    mov     %rsi, %r11               /* r11 = vector chunk count         */

.Lpass:
    /* ---- vectorized part: chunks of 4 interior points ----
       chunk k covers interior indices 4k+1 .. 4k+4;
       rax = byte offset of index 4k within src, starts at 0, step 32.
       loads:  (%r8,%rax)     -> indices 4k   .. 4k+3   (= idx-1..idx+2)
               8(%r8,%rax)    -> indices 4k+1 .. 4k+4   (= idx  ..idx+3)
               16(%r8,%rax)   -> indices 4k+2 .. 4k+5   (= idx+1..idx+4)
       store:  8(%r9,%rax)    -> indices 4k+1 .. 4k+4           */
    mov     %r11, %rsi
    xor     %eax, %eax
    test    %r11, %r11
    je      .Lscalinit
.Lvec:
    vmovupd (%r8,%rax), %ymm0
    vmovupd 8(%r8,%rax), %ymm1
    vmovupd 16(%r8,%rax), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  .Lc3(%rip), %ymm0, %ymm0
    vmovupd %ymm0, 8(%r9,%rax)
    add     $32, %rax
    sub     $1, %rsi
    jne     .Lvec

.Lscalinit:
    /* ---- scalar part for the (m & 3) remaining interior points ----
       rax ended at 32*vec_iters = byte offset of index 4*vec_iters,
       which is exactly idx-1 of the first remainder point.          */
    mov     %r11, %rcx
    shl     $5, %rcx                 /* rcx = 32 * vec_iters             */
    mov     %r10, %rdx
    test    %rdx, %rdx
    je      .Lendpass
.Lscal:
    vmovsd  (%r8,%rcx), %xmm0
    vaddsd  8(%r8,%rcx), %xmm0, %xmm0
    vaddsd  16(%r8,%rcx), %xmm0, %xmm0
    vdivsd  .Lc3(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, 8(%r9,%rcx)
    add     $8, %rcx
    sub     $1, %rdx
    jne     .Lscal

.Lendpass:
    xchg    %r8, %r9                 /* swap src/dst for the other pass  */
    sub     $1, %rdi
    jne     .Lpass

    vzeroupper
    ret
.Lendjacobi1d:
    .size   jacobi1d, .Lendjacobi1d - jacobi1d

    .section .rodata
    .align  32
.Lc3:
    .double 3.0
    .double 3.0
    .double 3.0
    .double 3.0
