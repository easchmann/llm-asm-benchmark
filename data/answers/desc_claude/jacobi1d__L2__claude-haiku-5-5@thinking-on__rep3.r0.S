/* void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * Phases alternate direction: even phases read A and write B, odd phases
 * read B and write A. Phase count is 2*tsteps, so the final result lands
 * in A. Interior points 1..n-2 are updated with AVX2 (4 doubles per
 * iteration) plus a scalar tail. Division is by 3.0 (not multiplication by
 * 1/3), so results match a straightforward C implementation bit-for-bit.
 *
 * Register use (all caller-saved, no stack frame needed):
 *   r8  : phases remaining
 *   r9  : n-1 (exclusive end of the interior loop)
 *   r10 : source array
 *   r11 : destination array
 *   rax : loop index i
 *   rdx : temporary (i+4 bound check)
 *   ymm15: broadcast of 3.0
 */

    .section .rodata
    .balign 8
.Lthree:
    .double 3.0

    .text
    .globl jacobi1d
    .type  jacobi1d, @function

jacobi1d:
    test    %rdi, %rdi              # if tsteps <= 0, nothing to do
    jle     .Lret

    lea     (%rdi,%rdi), %r8        # r8 = 2*tsteps phases
    lea     -1(%rsi), %r9           # r9 = n-1 (exclusive end)
    vbroadcastsd .Lthree(%rip), %ymm15
    mov     %rdx, %r10              # src = A
    mov     %rcx, %r11              # dst = B

.Lphase:
    mov     $1, %rax                # i = 1
.Lvec:
    lea     4(%rax), %rdx           # if i+4 > n-1, leave vector loop
    cmp     %r9, %rdx
    ja      .Ltail

    vmovupd -8(%r10,%rax,8), %ymm0  # A[i-1 .. i+2]
    vmovupd (%r10,%rax,8), %ymm1    # A[i   .. i+3]
    vmovupd 8(%r10,%rax,8), %ymm2   # A[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0     # (A[i-1] + A[i])
    vaddpd  %ymm2, %ymm0, %ymm0     # (... + A[i+1])
    vdivpd  %ymm15, %ymm0, %ymm0    # / 3.0
    vmovupd %ymm0, (%r11,%rax,8)    # dst[i .. i+3]

    mov     %rdx, %rax              # i += 4
    jmp     .Lvec

.Ltail:
    cmp     %r9, %rax               # scalar remainder
    jae     .Lpdone
    vmovsd  -8(%r10,%rax,8), %xmm0
    vaddsd  (%r10,%rax,8), %xmm0, %xmm0
    vaddsd  8(%r10,%rax,8), %xmm0, %xmm0
    vdivsd  .Lthree(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    inc     %rax
    jmp     .Ltail

.Lpdone:
    xchg    %r10, %r11              # swap src and dst for next phase
    dec     %r8
    jnz     .Lphase

    vzeroupper

.Lret:
    ret

    .size jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
