/* void axpy(long n, double a, const double *x, double *y)
 *   y[i] += a * x[i] for i in [0, n)
 *
 * SysV AMD64 ABI:
 *   rdi = n, xmm0 = a, rsi = x, rdx = y
 *
 * Uses AVX (VEX-encoded) only. Multiply and add are separate
 * instructions (no FMA), so rounding matches a plain y += a*x in C.
 * Unaligned loads/stores (vmovupd/vmovsd) are used, so no alignment
 * requirements are imposed on x or y.
 */

    .text
    .globl axpy
    .type  axpy, @function

axpy:
    test    %rdi, %rdi
    jle     .Ldone                  # n <= 0: nothing to do

    vbroadcastsd %xmm0, %ymm0       # ymm0 = {a, a, a, a}
                                    # low lane xmm0 still holds a for scalar tail

    xor     %ecx, %ecx              # i = 0
    mov     %rdi, %rax
    and     $-8, %rax               # rax = n rounded down to a multiple of 8

    # Main loop: 8 doubles per iteration (two ymm vectors)
.Lloop8:
    cmp     %rax, %rcx
    jae     .Ltail4
    vmovupd      (%rsi,%rcx,8), %ymm1
    vmovupd    32(%rsi,%rcx,8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd       (%rdx,%rcx,8), %ymm1, %ymm1
    vaddpd     32(%rdx,%rcx,8), %ymm2, %ymm2
    vmovupd %ymm1,      (%rdx,%rcx,8)
    vmovupd %ymm2,    32(%rdx,%rcx,8)
    add     $8, %rcx
    jmp     .Lloop8

    # At most one block of 4 remains
.Ltail4:
    lea     4(%rcx), %r8
    cmp     %rdi, %r8
    ja      .Ltail1                 # i + 4 > n
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rcx,8)
    add     $4, %rcx

    # Scalar tail: at most 3 remaining elements
.Ltail1:
    cmp     %rdi, %rcx
    jae     .Lend
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rcx,8)
    add     $1, %rcx
    jmp     .Ltail1

.Lend:
    vzeroupper                      # avoid AVX/SSE transition penalties
.Ldone:
    ret

    .size  axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
