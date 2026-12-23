/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI argument registers:
 *      n -> %rdi          (INTEGER class)
 *      a -> %xmm0         (SSE class)
 *      x -> %rsi          (INTEGER class — the next free integer register!)
 *
 * (The previous version used %rdx for x, which is never used for the third
 * argument of this signature; that bogus pointer is what caused SIGSEGV.)
 *
 * Computes x[i] = x[i] * a for i = 0 .. n-1, in place.
 *
 * Pure multiply only (vmulpd / vmulsd, no FMA), so each element is computed
 * exactly like the scalar C expression `x[i] * a`.
 * Unaligned loads/stores are used, so any pointer alignment is accepted.
 */

        .text
        .p2align 4
        .globl  scal
        .type   scal, @function
scal:
        testq   %rdi, %rdi              # n <= 0 ?  (n is normally >= 1)
        jle     .Ldone

        vbroadcastsd %xmm0, %ymm0       # ymm0 = (a, a, a, a)
                                        # (xmm0 low 64 bits are still a)

        movq    %rsi, %rax              # rax = running pointer into x
        movq    %rdi, %rcx              # rcx = remaining element count

        # ---------- 8 elements per iteration (2 x ymm) ----------
        cmpq    $8, %rcx
        jb      .Lt8

        .p2align 4
.Lloop8:
        vmovupd (%rax), %ymm1
        vmovupd 32(%rax), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm1, (%rax)
        vmovupd %ymm2, 32(%rax)
        addq    $64, %rax
        subq    $8, %rcx
        cmpq    $8, %rcx
        jae     .Lloop8

        # Remaining count is < 8 here, so bits 2..0 of %rcx describe it.
.Lt8:
        btq     $2, %rcx                # rcx & 4 ?
        jnc     .Lt4
        vmovupd (%rax), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rax)
        addq    $32, %rax

.Lt4:
        btq     $1, %rcx                # rcx & 2 ?
        jnc     .Lt2
        vmovupd (%rax), %xmm1           # xmm0 = (a, a) here
        vmulpd  %xmm0, %xmm1, %xmm1
        vmovupd %xmm1, (%rax)
        addq    $16, %rax

.Lt2:
        btq     $0, %rcx                # rcx & 1 ?
        jnc     .Ldone
        vmovsd  (%rax), %xmm1           # xmm0 low 64 bits = a
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rax)

.Ldone:
        vzeroupper
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
