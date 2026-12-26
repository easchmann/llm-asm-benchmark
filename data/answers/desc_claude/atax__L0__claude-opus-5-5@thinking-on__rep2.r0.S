# atax(m, n, A, x, y, tmp)
# SysV ABI: rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# Each tmp[i] is accumulated with AVX vectors, so its summation order
# differs from the sequential C loop. Results can differ in the last bits.
# The y update keeps a separate multiply and add (no FMA), so each
# y[j] += A[i][j] * tmp[i] rounds the same way as the C code.

        .text
        .globl  atax
        .type   atax, @function
atax:
        # ---- y[j] = 0 for all j ----
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %r11, %r11
.Lz4:
        leaq    4(%r11), %rax
        cmpq    %rsi, %rax
        ja      .Lz1
        vmovupd %ymm0, (%r8,%r11,8)
        movq    %rax, %r11
        jmp     .Lz4
.Lz1:
        cmpq    %rsi, %r11
        jae     .Lzdone
        vmovsd  %xmm0, (%r8,%r11,8)
        incq    %r11
        jmp     .Lz1
.Lzdone:

        movq    %rdx, %r10          # r10 = pointer to current row of A
        xorq    %rax, %rax          # rax = i

.Lrow:
        # ---- tmp[i] = dot(A[i,:], x) ----
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        xorq    %r11, %r11          # j
.Ld8:
        leaq    8(%r11), %rdx
        cmpq    %rsi, %rdx
        ja      .Ld4
        vmovupd (%r10,%r11,8), %ymm2
        vmulpd  (%rcx,%r11,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%r10,%r11,8), %ymm3
        vmulpd  32(%rcx,%r11,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        movq    %rdx, %r11
        jmp     .Ld8
.Ld4:
        leaq    4(%r11), %rdx
        cmpq    %rsi, %rdx
        ja      .Ldr
        vmovupd (%r10,%r11,8), %ymm2
        vmulpd  (%rcx,%r11,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        movq    %rdx, %r11
.Ldr:
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
.Ld1:
        cmpq    %rsi, %r11
        jae     .Lddone
        vmovsd  (%r10,%r11,8), %xmm1
        vmulsd  (%rcx,%r11,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %r11
        jmp     .Ld1
.Lddone:
        vmovsd  %xmm0, (%r9,%rax,8)
        vbroadcastsd %xmm0, %ymm2   # ymm2 = tmp[i] broadcast

        # ---- y[j] += A[i,j] * tmp[i] ----
        xorq    %r11, %r11
.Ly4:
        leaq    4(%r11), %rdx
        cmpq    %rsi, %rdx
        ja      .Ly1
        vmovupd (%r10,%r11,8), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  (%r8,%r11,8), %ymm3, %ymm3
        vmovupd %ymm3, (%r8,%r11,8)
        movq    %rdx, %r11
        jmp     .Ly4
.Ly1:
        cmpq    %rsi, %r11
        jae     .Lydone
        vmovsd  (%r10,%r11,8), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  (%r8,%r11,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%r11,8)
        incq    %r11
        jmp     .Ly1
.Lydone:
        leaq    (%r10,%rsi,8), %r10 # next row
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lrow

        vzeroupper
        ret
        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
