/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * 1-D Jacobi stencil: for each of tsteps iterations:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i = 1 .. n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i = 1 .. n-2
 * Boundary elements A[0], A[n-1], B[0], B[n-1] are never written.
 *
 * Vectorized with AVX (256-bit = 4 doubles) for the bulk of the loop,
 * with a scalar cleanup loop for the remainder. Only caller-saved
 * registers are used (plus ymm15 for the constant 3.0; all ymm
 * registers are caller-saved under the SysV ABI).
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

/*
 * SWEEP dst, src
 * Performs: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3 for i = 1..n-2
 * %dst and %src hold the array pointers; %rsi holds n.
 *
 * The vector loop processes floor(m/4) groups of 4 interior elements,
 * starting at element index 1 (byte offset 8); the last group starts at
 * index 4*floor(m/4)-3 <= m-3, so every store stays inside indices
 * 1..n-2 and every load stays inside 0..n-1.  The vector loop runs while
 * rax < 8 + 32*floor(m/4); rax ends exactly at that value, i.e. at the
 * offset of the next unprocessed element, and m - 4*floor(m/4) = m & 3
 * elements are then handled by the scalar loop.
 *
 * Clobbers: %rax, %r8, %r10, %r11, %ymm0-2. Leaves ymm15 (3.0), %rdi,
 * %rsi, %rdx, %rcx untouched.
 */
.macro SWEEP dst, src
        mov     %rsi, %r11
        sub     $2, %r11               # r11 = m = n - 2 (interior elements)
        mov     %r11, %r8
        and     $-4, %r8               # r8 = 4*floor(m/4) elements
        shl     $3, %r8                # r8 = 32*floor(m/4) bytes
        add     $8, %r8                # r8 = first offset past the vector loop
        mov     $8, %rax               # rax = byte offset of element index 1
.Lvec\@:
        cmp     %r8, %rax
        jae     .Lscal\@               # no full vector of 4 left
        vmovupd -8(\src,%rax), %ymm0   # src[i-1 .. i+2]
        vmovupd   (\src,%rax), %ymm1   # src[i   .. i+3]
        vmovupd  8(\src,%rax), %ymm2   # src[i+1 .. i+4]
        vaddpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm1
        vdivpd  %ymm15, %ymm1, %ymm1   # divide by 3
        vmovupd %ymm1, (\dst,%rax)     # dst[i .. i+3]
        add     $32, %rax
        jmp     .Lvec\@
.Lscal\@:
        mov     %r11, %r10
        and     $3, %r10               # r10 = m % 4 remaining elements
        jz      .Ldone\@
.Lsc1\@:
        vmovsd  -8(\src,%rax), %xmm0
        vmovsd    (\src,%rax), %xmm1
        vmovsd   8(\src,%rax), %xmm2
        vaddsd  %xmm0, %xmm1, %xmm1
        vaddsd  %xmm2, %xmm1, %xmm1
        vdivsd  %xmm15, %xmm1, %xmm1
        vmovsd  %xmm1, (\dst,%rax)
        add     $8, %rax
        sub     $1, %r10
        jnz     .Lsc1\@
.Ldone\@:
.endm

jacobi1d:
        /* %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B */
        vmovupd .Lc3(%rip), %ymm15     # ymm15 = {3.0, 3.0, 3.0, 3.0}

.Ltsteps:
        SWEEP   %rcx, %rdx             # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
        SWEEP   %rdx, %rcx             # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
        sub     $1, %rdi
        jnz     .Ltsteps

        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata.cst32, "aM", @progbits, 32
        .align  32
.Lc3:
        .double 3.0, 3.0, 3.0, 3.0
