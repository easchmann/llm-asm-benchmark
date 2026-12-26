/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * 1D Jacobi stencil kernel (System V x86-64, GNU as, AT&T syntax).
 *
 * Per time step:
 *   for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *   for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 *
 * Elements 0 and n-1 of both arrays are never written (fixed boundaries).
 * Uses AVX (256-bit) for the interior, scalar SSE/AVX for the remainder.
 * The division by 3 is a true division (vdivpd/vdivsd), matching the
 * bit-exact result of a scalar C implementation.
 */

    .section .rodata
    .balign 32
.Lconst3:
    .double 3.0
    .double 3.0
    .double 3.0
    .double 3.0

    .text

/*
 * Macro: one stencil pass
 *   \src : register holding source array pointer
 *   \dst : register holding destination array pointer
 * Uses: %rax (byte offset), %r14 (total bytes = 8*(n-2)),
 *       %r15 (vectorized bytes = 8*((n-2) & ~7)), %ymm0-2 / %xmm0.
 * Interior elements only: writes dst[1 .. n-2] using dst[i] = f(src[i-1..i+1]).
 */
    .macro JPHASE src, dst
    xor %eax, %eax                  # byte offset of current element
.Lvec\@:
    cmp %r15, %rax                  # 2 x 4 doubles per iteration
    jae .Lsca\@
    vmovupd (\src,%rax), %ymm0
    vmovupd 8(\src,%rax), %ymm1
    vmovupd 16(\src,%rax), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd .Lconst3(%rip), %ymm0, %ymm0
    vmovupd %ymm0, 8(\dst,%rax)     # dst halves are src + 1 element
    vmovupd 32(\src,%rax), %ymm0
    vmovupd 40(\src,%rax), %ymm1
    vmovupd 48(\src,%rax), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd .Lconst3(%rip), %ymm0, %ymm0
    vmovupd %ymm0, 40(\dst,%rax)
    add $64, %rax
    jmp .Lvec\@
.Lsca\@:
    cmp %r14, %rax                  # scalar remainder (up to 7 elements)
    jae .Lend\@
    vmovsd (\src,%rax), %xmm0
    vaddsd 8(\src,%rax), %xmm0, %xmm0
    vaddsd 16(\src,%rax), %xmm0, %xmm0
    vdivsd .Lconst3(%rip), %xmm0, %xmm0
    vmovsd %xmm0, 8(\dst,%rax)
    add $8, %rax
    jmp .Lsca\@
.Lend\@:
    .endm

    .globl jacobi1d
    .type jacobi1d, @function
    .p2align 5
jacobi1d:
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdx, %r12                  # r12 = A
    mov %rcx, %r13                  # r13 = B
    mov %rsi, %rax
    sub $2, %rax                    # rax = n - 2 (interior element count)
    shl $3, %rax                    # rax = interior count in bytes
    mov %rax, %r14                  # r14 = total interior bytes
    and $-64, %rax                  # keep whole 8-double groups
    mov %rax, %r15                  # r15 = vectorized portion in bytes

.Louter:
    JPHASE %r12, %r13               # B[i] = avg3(A[i-1], A[i], A[i+1])
    JPHASE %r13, %r12               # A[i] = avg3(B[i-1], B[i], B[i+1])
    dec %rdi                        # tsteps--
    jne .Louter

    vzeroupper                      # clear dirty upper YMM state
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
    .size jacobi1d, .-jacobi1d
