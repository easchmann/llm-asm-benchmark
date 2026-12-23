/*
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 * Radix-2 decimation-in-time FFT.
 *   rdi = n   (power of two, >= 1)
 *   rsi = tw  (n/2 complex twiddles: tw[m] = exp(-2*pi*i*m/n), interleaved)
 *   rdx = x   (n complex numbers, interleaved, input)
 *   rcx = y   (n complex numbers, output; used as scratch workspace)
 *
 * Uses y as scratch: y is written before being read, and ends up holding
 * the DFT of x. No AVX-512, no FMA, no function calls.
 */
    .text
    .globl fft
    .type fft, @function
fft:
    cmpq $1, %rdi
    je .Ln1
    cmpq $2, %rdi
    je .Ln2

/* ---------------- n >= 4 ---------------- */

/* Phase 1: bit-reversed copy  y[j] = x[bitrev(j)]
 * r10 = 16*n (end), r8 = running bit-reversed index r,
 * rax = byte index of j, r9/r11 temporaries. */
    movq %rdi, %r10
    shlq $4, %r10               /* r10 = 16*n */
    vmovups (%rdx), %xmm0       /* j = 0 : bitrev(0) = 0 */
    vmovups %xmm0, (%rcx)
    xorl %r8d, %r8d             /* r = 0 */
    movl $16, %eax              /* byte offset of j = 1 */
.Lcopy:
    /* increment r from bitrev(j-1) to bitrev(j) */
    movq %rdi, %r9
    shrq $1, %r9                /* m = highest bit of n */
.Lrev:
    testq %r9, %r8
    jz .Lset
    xorq %r9, %r8               /* carry ripples in reversed bit order */
    shrq $1, %r9
    jmp .Lrev
.Lset:
    orq %r9, %r8
    /* y[j] = x[r] */
    movq %r8, %r11
    shlq $4, %r11
    vmovups (%rdx,%r11,1), %xmm0
    vmovups %xmm0, (%rcx,%rax,1)
    addq $16, %rax
    cmpq %r10, %rax
    jb .Lcopy

/* Phase 2: stage m = 2 (twiddle = 1): y[2i] += y[2i+1], y[2i+1] = ... */
    movq %rcx, %rax
    movq %rdi, %r11
    shrq $1, %r11               /* n/2 butterflies */
.Lst1:
    vmovups (%rax), %xmm0       /* u = y[p] */
    vmovups 16(%rax), %xmm1     /* v = y[p+1] */
    vaddpd %xmm1, %xmm0, %xmm2
    vsubpd %xmm1, %xmm0, %xmm3
    vmovups %xmm2, (%rax)       /* y[p]   = u + v */
    vmovups %xmm3, 16(%rax)     /* y[p+1] = u - v */
    addq $32, %rax
    decq %r11
    jnz .Lst1

/* Phase 3: stages m = 4 .. n
 * r8  = 8*m  : byte distance between p and q (= 16*half)
 * r10 = g = n/m : twiddle index stride in complexes
 * rdi = block counter, rax = current position in y,
 * rdx = current twiddle pair pointer, r9 = 16*g bytes,
 * r11 = t-pair counter = m/4.
 * Per t-pair (t, t+1) and block k0:
 *   p_i    = k0+t+i,  q_i = k0+t+i+half      (i = 0,1)
 *   u vec  = y[p0], y[p1]   (contiguous 32B)
 *   v vec  = y[q0], y[q1]   (contiguous 32B)
 *   W      = (tw[t*g], tw[(t+1)*g])
 *   y[p_i] = u_i + v_i * W_i ;  y[q_i] = u_i - v_i * W_i
 */
    movl $32, %r8d              /* r8 = 8*m bytes with m = 4 */
    movq %rdi, %r10
    shrq $2, %r10               /* r10 = g = n/4 */
.Lstage:
    movq %r10, %r9
    shlq $4, %r9                /* r9 = 16*g bytes (distance of twiddle pair) */
    movq %r10, %rdi             /* number of blocks = g */
    movq %rcx, %rax             /* first block base */
.Lblock:
    movq %rsi, %rdx             /* rdx = &tw[t*g], starts at tw[0] */
    movq %r8, %r11
    shrq $5, %r11               /* t-pairs per block = m/4 */
.Ltpair:
    vmovups (%rdx), %xmm1                     /* w_t   = (wr0, wi0) */
    vmovups (%rdx,%r9,1), %xmm2               /* w_t+1 = (wr1, wi1) */
    vinsertf128 $1, %xmm2, %ymm1, %ymm1       /* W = (wr0,wi0,wr1,wi1) */
    vpermilpd $5, %ymm1, %ymm2                /* WB = (wi0,wr0,wi1,wr1) */
    vmovups (%rax), %ymm3                     /* U = (u0, u1) */
    vmovups (%rax,%r8,1), %ymm4               /* V = (v0, v1) */
    vpermilpd $0, %ymm4, %ymm0                /* (re0,re0,re1,re1) */
    vmulpd %ymm1, %ymm0, %ymm0                /* P = (re0*wr0, re0*wi0, ...) */
    vpermilpd $255, %ymm4, %ymm5              /* (im0,im0,im1,im1) */
    vmulpd %ymm2, %ymm5, %ymm5                /* Q = (im0*wi0, im0*wr0, ...) */
    vaddsubpd %ymm5, %ymm0, %ymm5             /* R = V*W (per lane pair) */
    vaddpd %ymm5, %ymm3, %ymm0
    vsubpd %ymm5, %ymm3, %ymm4
    vmovups %ymm0, (%rax)                     /* y[p_i]   = u_i + v_i*W_i */
    vmovups %ymm4, (%rax,%r8,1)               /* y[q_i]   = u_i - v_i*W_i */
    leaq (%rdx,%r9,2), %rdx                   /* advance to tw[(t+2)*g], tw[(t+3)*g] */
    addq $32, %rax                            /* t += 2 */
    decq %r11
    jnz .Ltpair
    addq %r8, %rax              /* rax was at block base + 8m; now next block */
    decq %rdi
    jnz .Lblock
    addq %r8, %r8               /* m *= 2 */
    shrq $1, %r10               /* g /= 2 */
    jnz .Lstage
    ret

/* ---------------- special cases ---------------- */
.Ln1:                           /* n == 1 : y[0] = x[0] */
    vmovups (%rdx), %xmm0
    vmovups %xmm0, (%rcx)
    ret

.Ln2:                           /* n == 2 : y0 = x0+x1, y1 = x0-x1 */
    vmovups (%rdx), %xmm0
    vmovups 16(%rdx), %xmm1
    vaddpd %xmm1, %xmm0, %xmm2
    vsubpd %xmm1, %xmm0, %xmm3
    vmovups %xmm2, (%rcx)
    vmovups %xmm3, 16(%rcx)
    ret

    .size fft, .-fft
