/* jacobi1d.S
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * Each half-sweep reads one array and writes the other, so the sweeps alternate
 * source and destination pointers. The loop runs 2*tsteps half-sweeps; the
 * first writes B from A, the second writes A from B, and so on. An even number
 * of half-sweeps leaves the final result in A, as required.
 *
 * Each element is computed as ((left + center) + right) / 3.0, the same
 * evaluation order as the scalar C expression, so results are bit-identical.
 *
 * Register use (all caller-saved, so no pushes are needed):
 *   rdi = tsteps    rsi = n     rdx = A     rcx = B
 *   r8  = half-sweeps remaining
 *   r10 = source array, r11 = destination array
 *   rax = element index i (1 .. n-2)
 *   r9  = loop limit
 *
 * Main loop: 4 doubles per iteration with AVX (ymm), then a scalar tail.
 * Only AVX/AVX2-era VEX instructions are used. No AVX-512 and no calls.
 */

    .section .rodata
    .align 8
.LC3:
    .double 3.0

    .text
    .globl jacobi1d
    .type  jacobi1d, @function

jacobi1d:
    test    %rdi, %rdi
    jle     .Ldone                      # nothing to do if tsteps <= 0

    vbroadcastsd .LC3(%rip), %ymm15     # ymm15 = {3.0, 3.0, 3.0, 3.0}

    lea     (%rdi,%rdi), %r8            # r8 = 2 * tsteps half-sweeps
    mov     %rdx, %r10                  # src = A
    mov     %rcx, %r11                  # dst = B

.Lhalf:
    # ---- one half-sweep: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3, 1 <= i <= n-2 ----
    mov     $1, %rax                    # i = 1

    # Vector loop: process i..i+3 while i+3 <= n-2, i.e. i <= n-5
    lea     -5(%rsi), %r9
.Lvec:
    cmp     %r9, %rax
    jg      .Lvec_done
    vmovupd -8(%r10,%rax,8), %ymm0      # src[i-1 .. i+2]
    vaddpd  (%r10,%rax,8), %ymm0, %ymm0 # + src[i   .. i+3]
    vaddpd  8(%r10,%rax,8), %ymm0, %ymm0# + src[i+1 .. i+4]
    vdivpd  %ymm15, %ymm0, %ymm0        # / 3.0
    vmovupd %ymm0, (%r11,%rax,8)        # dst[i .. i+3]
    add     $4, %rax
    jmp     .Lvec
.Lvec_done:

    # Scalar tail: finish while i <= n-2, i.e. i < n-1
    lea     -1(%rsi), %r9
.Lscal:
    cmp     %r9, %rax
    jge     .Lhalf_done
    vmovsd  -8(%r10,%rax,8), %xmm0
    vaddsd  (%r10,%rax,8), %xmm0, %xmm0
    vaddsd  8(%r10,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    inc     %rax
    jmp     .Lscal
.Lhalf_done:

    xchg    %r10, %r11                  # swap roles for the next half-sweep
    dec     %r8
    jnz     .Lhalf

    vzeroupper                          # avoid AVX-SSE transition penalties

.Ldone:
    ret

    .size jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
