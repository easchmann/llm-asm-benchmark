/*
 * void scal(long n, double a, double *x);
 *
 *   x[i] = a * x[i]   for i = 0 .. n-1   (in-place, n >= 1)
 *
 * System V AMD64 calling convention:
 *   n  -> %rdi
 *   a  -> %xmm0
 *   x  -> %rsi
 *
 * Strategy:
 *   - broadcast a into all 4 lanes of ymm0 (the low lane of xmm0 still holds a,
 *     so the scalar loop can use vmulsd with %xmm0)
 *   - the first m = n & ~7 elements are processed 8 doubles at a time with
 *     two ymm registers (8 doubles per iteration), using unaligned loads/stores
 *   - the remaining n & 7 elements (0..7) are handled with a scalar loop
 *   - the vector part covers [0, m) and the tail covers [m, n): never any
 *     overlapping ranges, so an element is never multiplied twice
 */

        .text
        .globl  scal
        .type   scal, @function
        .p2align 4
scal:
        testq   %rdi, %rdi              # nothing to do if n <= 0
        jle     .Ldone

        # ymm0 = (a, a, a, a); xmm0 low lane still == a
        vbroadcastsd    %xmm0, %ymm0

        movq    %rdi, %rdx
        andq    $7, %rdx                # rdx = n & 7  -> scalar remainder
        movq    %rdi, %rcx
        subq    %rdx, %rcx              # rcx = m = n - (n & 7)  (multiple of 8)
        jz      .Ltail                  # if m == 0, all elements are scalar

        leaq    (%rsi,%rcx,8), %rcx     # end pointer = x + m

        .p2align 4
.Lloop:
        vmovupd (%rsi), %ymm1           # x[i..i+4)
        vmovupd 32(%rsi), %ymm2         # x[i+4..i+8)
        vmulpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm1, (%rsi)
        vmovupd %ymm2, 32(%rsi)
        addq    $64, %rsi
        cmpq    %rcx, %rsi
        jb      .Lloop

.Ltail:
        testq   %rdx, %rdx
        jz      .Ldone

.Ltloop:
        vmovsd  (%rsi), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        subq    $1, %rdx
        jnz     .Ltloop

.Ldone:
        vzeroupper
        ret
        .size   scal, .-scal

        .section        .note.GNU-stack,"",@progbits
