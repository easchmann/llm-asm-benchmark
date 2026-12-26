# void jacobi2d(long tsteps, long n, double *A, double *B)
# System V: rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# The sum order inside each stencil matches the reference exactly:
#   center + left + right + down + up, then multiply by 0.2.

        .section .rodata
        .align 8
.Lpoint2:
        .double 0.2

        .text

# SWEEP src, dst
# For every interior point (i, j):
#   dst[i][j] = 0.2 * (src[i][j] + src[i][j-1] + src[i][j+1]
#                      + src[i+1][j] + src[i-1][j])
#
# Registers used inside the macro:
#   r8  = row stride in bytes (n*8), set by the caller
#   r9  = row index i
#   r11 = pointer to src[i-1][j]
#   r10 = pointer to dst[i][j]
#   rax = number of columns left in the current row
#
# Addressing relative to r11:
#   (%r11)          up     src[i-1][j]
#   (%r11,%r8)      center src[i][j]
#   -8(%r11,%r8)    left   src[i][j-1]
#   8(%r11,%r8)     right  src[i][j+1]
#   (%r11,%r8,2)    down   src[i+1][j]
.macro SWEEP src, dst
        mov     $1, %r9                 # i = 1
1:
        lea     -1(%r9), %r10
        imul    %r8, %r10               # (i-1)*stride
        lea     8(\src,%r10), %r11      # &src[i-1][1]
        lea     8(\dst,%r10), %r10
        add     %r8, %r10               # &dst[i][1]
        lea     -2(%rsi), %rax          # interior columns: n-2

# Vector loop: 4 columns per iteration
2:
        cmp     $4, %rax
        jb      3f
        vmovupd (%r11,%r8), %ymm0
        vaddpd  -8(%r11,%r8), %ymm0, %ymm0
        vaddpd  8(%r11,%r8), %ymm0, %ymm0
        vaddpd  (%r11,%r8,2), %ymm0, %ymm0
        vaddpd  (%r11), %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r10)
        add     $32, %r11
        add     $32, %r10
        sub     $4, %rax
        jmp     2b

# Scalar remainder: 1 column per iteration
3:
        test    %rax, %rax
        jz      4f
5:
        vmovsd  (%r11,%r8), %xmm0
        vaddsd  -8(%r11,%r8), %xmm0, %xmm0
        vaddsd  8(%r11,%r8), %xmm0, %xmm0
        vaddsd  (%r11,%r8,2), %xmm0, %xmm0
        vaddsd  (%r11), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r10)
        add     $8, %r11
        add     $8, %r10
        dec     %rax
        jnz     5b

# Next row: loop while i < n-1
4:
        inc     %r9
        lea     -1(%rsi), %rax
        cmp     %rax, %r9
        jb      1b
.endm

        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        test    %rdi, %rdi
        jle     .Ldone
        cmp     $3, %rsi
        jl      .Ldone

        vbroadcastsd .Lpoint2(%rip), %ymm15
        lea     0(,%rsi,8), %r8         # row stride in bytes

.Ltloop:
        SWEEP   %rdx, %rcx              # B <- stencil(A)
        SWEEP   %rcx, %rdx              # A <- stencil(B)
        dec     %rdi
        jnz     .Ltloop

.Ldone:
        vzeroupper
        ret
        .size   jacobi2d, .-jacobi2d

        .section .note.GNU-stack,"",@progbits
