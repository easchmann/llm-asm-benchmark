# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each time step does two full sweeps:
#   1. B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
#   2. A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
# The additions are done in that left-to-right order, with no FMA.
# This makes the results match the scalar C code bit for bit.

        .text

# SWEEP src, dst : dst interior = stencil(src)
# r8 = row stride in bytes, r9 = m = n-2, ymm15 = broadcast 0.2
.macro SWEEP src, dst
        lea     8(\src,%r8), %r10          # &src[1][1]
        lea     8(\dst,%r8), %r11          # &dst[1][1]
        mov     %r9, %r12                  # row counter
1:
        lea     (%r10,%r8), %r14           # row below (i+1)
        mov     %r10, %r15
        sub     %r8, %r15                  # row above (i-1)
        xor     %eax, %eax                 # j offset (0 .. m-1)
2:
        lea     4(%rax), %r13
        cmp     %r9, %r13
        ja      3f
        vmovupd (%r10,%rax,8), %ymm0
        vaddpd  -8(%r10,%rax,8), %ymm0, %ymm0
        vaddpd  8(%r10,%rax,8), %ymm0, %ymm0
        vaddpd  (%r14,%rax,8), %ymm0, %ymm0
        vaddpd  (%r15,%rax,8), %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%rax,8)
        mov     %r13, %rax
        jmp     2b
3:
        cmp     %r9, %rax
        jae     4f
        vmovsd  (%r10,%rax,8), %xmm0
        vaddsd  -8(%r10,%rax,8), %xmm0, %xmm0
        vaddsd  8(%r10,%rax,8), %xmm0, %xmm0
        vaddsd  (%r14,%rax,8), %xmm0, %xmm0
        vaddsd  (%r15,%rax,8), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%rax,8)
        inc     %rax
        jmp     3b
4:
        add     %r8, %r10
        add     %r8, %r11
        dec     %r12
        jnz     1b
.endm

        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        lea     (,%rsi,8), %r8             # row stride in bytes
        lea     -2(%rsi), %r9              # m = n - 2 (>= 1)
        vbroadcastsd .Lfifth(%rip), %ymm15

.Ltloop:
        SWEEP   %rdx, %rcx                 # B = stencil(A)
        SWEEP   %rcx, %rdx                 # A = stencil(B)
        dec     %rdi
        jnz     .Ltloop

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align  8
.Lfifth:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
