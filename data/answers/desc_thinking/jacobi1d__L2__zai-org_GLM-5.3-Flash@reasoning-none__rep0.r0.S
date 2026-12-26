# ---------------------------------------------------------------------------
# jacobi1d -- 3-point Jacobi stencil
#
#   void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V AMD64 (Linux):   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Per time step:
#   for i in 1 .. n-2 :  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
#   for i in 1 .. n-2 :  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
# Elements 0 and n-1 of both arrays are never written.
#
# Vectorization (AVX, 4 doubles / ymm):
#   interior = n-2 ; nv = interior >> 2 blocks of 4 starting at i = 1 ;
#   the remaining (interior & 3) points are done in scalar code.
#   A block starting at i = s loads source elements [s-1 .. s+4]; for every
#   issued block s <= n-5, so all accesses stay within [0, n-1].
#   Grouping and rounding match the C expression ((x0+x1)+x2)/3 exactly
#   (real vdivpd/vdivsd, same association as scalar C code).
# ---------------------------------------------------------------------------

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4
jacobi1d:
        /* interior = n - 2 (contract guarantees n >= 3, guard anyway) */
        lea     -2(%rsi), %rax          # rax = n - 2  = number of interior pts
        test    %rax, %rax
        jle     .Lret

        /* nv   = interior >> 2   -> r8  : number of 4-lane vector blocks
           tail = interior & 3   -> r9  : scalar remainder count            */
        mov     %rax, %r8
        shr     $2, %r8
        and     $3, %eax
        mov     %rax, %r9

        /* ymm3 = 3.0 broadcast (its low xmm lane serves the scalar tail) */
        vbroadcastsd .Lthree(%rip), %ymm3

.Ltime:
        /* ------------- pass 1 : B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ------ */
        mov     %r8, %rax               # block counter
        mov     %rdx, %r10              # r10 -> src element (i-1) of block s=1
        lea     8(%rcx), %r11           # r11 -> dst element  i    of block s=1
        test    %rax, %rax
        je      .Lp1tail
        .p2align 4
.Lp1vec:
        vmovupd (%r10), %ymm0           # A[s-1 .. s+2]      (left  neighbors)
        vmovupd 8(%r10), %ymm1          # A[s   .. s+3]      (center values )
        vmovupd 16(%r10), %ymm2         # A[s+1 .. s+4]      (right neighbors)
        vaddpd  %ymm1, %ymm0, %ymm0     # A[i-1] + A[i]
        vaddpd  %ymm2, %ymm0, %ymm0     #         + A[i+1]
        vdivpd  %ymm3, %ymm0, %ymm0     #         / 3
        vmovupd %ymm0, (%r11)           # B[s .. s+3]
        add     $32, %r10
        add     $32, %r11
        dec     %rax
        jne     .Lp1vec

.Lp1tail:
        mov     %r9, %rsi               # scalar remainder count
        test    %rsi, %rsi
        je      .Lpass2
.Lp1scal:
        vmovsd  (%r10), %xmm0           # A[i-1]
        vmovsd  8(%r10), %xmm1          # A[i]
        vmovsd  16(%r10), %xmm2         # A[i+1]
        vaddsd  %xmm1, %xmm0, %xmm0     # A[i-1] + A[i]
        vaddsd  %xmm2, %xmm0, %xmm0     #         + A[i+1]
        vdivsd  %xmm3, %xmm0, %xmm0     #         / 3
        vmovsd  %xmm0, (%r11)           # B[i]
        add     $8, %r10
        add     $8, %r11
        dec     %rsi
        jne     .Lp1scal

        /* ------------- pass 2 : A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ------ */
.Lpass2:
        mov     %r8, %rax
        mov     %rcx, %r10              # r10 -> B (source)
        lea     8(%rdx), %r11           # r11 -> A + 1 (destination)
        test    %rax, %rax
        je      .Lp2tail
        .p2align 4
.Lp2vec:
        vmovupd (%r10), %ymm0           # B[s-1 .. s+2]
        vmovupd 8(%r10), %ymm1          # B[s   .. s+3]
        vmovupd 16(%r10), %ymm2         # B[s+1 .. s+4]
        vaddpd  %ymm1, %ymm0, %ymm0     # B[i-1] + B[i]
        vaddpd  %ymm2, %ymm0, %ymm0     #         + B[i+1]
        vdivpd  %ymm3, %ymm0, %ymm0     #         / 3
        vmovupd %ymm0, (%r11)           # A[s .. s+3]
        add     $32, %r10
        add     $32, %r11
        dec     %rax
        jne     .Lp2vec

.Lp2tail:
        mov     %r9, %rsi
        test    %rsi, %rsi
        je      .Lstepdone
.Lp2scal:
        vmovsd  (%r10), %xmm0           # B[i-1]
        vmovsd  8(%r10), %xmm1          # B[i]
        vmovsd  16(%r10), %xmm2         # B[i+1]
        vaddsd  %xmm1, %xmm0, %xmm0     # B[i-1] + B[i]
        vaddsd  %xmm2, %xmm0, %xmm0     #         + B[i+1]
        vdivsd  %xmm3, %xmm0, %xmm0     #         / 3
        vmovsd  %xmm0, (%r11)           # A[i]
        add     $8, %r10
        add     $8, %r11
        dec     %rsi
        jne     .Lp2scal

.Lstepdone:
        dec     %rdi                    # one full time step finished
        jne     .Ltime

.Lret:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 3
.Lthree:
        .double 3.0
