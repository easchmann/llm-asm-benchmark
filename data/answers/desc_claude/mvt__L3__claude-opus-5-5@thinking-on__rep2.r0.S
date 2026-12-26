# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Single pass over A:
#   for i: x1[i] += sum_j A[i][j]*y_1[j]
#          x2[j] += A[i][j]*y_2[i]   for all j

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        pushq   %rbx

        movq    %rdi, %rbx
        andq    $-4, %rbx               # rbx = n rounded down to a multiple of 4

        xorq    %r10, %r10              # i = 0
        movq    %r9, %r11               # r11 = &A[i*n]

.Louter:
        vbroadcastsd (%r8,%r10,8), %ymm1   # ymm1 = y_2[i] in all lanes
        vxorpd  %ymm0, %ymm0, %ymm0        # dot product accumulator
        xorq    %rax, %rax                 # j = 0

        cmpq    %rbx, %rax
        jge     .Lreduce

.Lvec:
        vmovupd (%r11,%rax,8), %ymm2       # A[i][j..j+3]
        vmulpd  (%rcx,%rax,8), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0        # acc += A*y_1
        vmulpd  %ymm1, %ymm2, %ymm4        # A*y_2[i]
        vaddpd  (%rdx,%rax,8), %ymm4, %ymm4
        vmovupd %ymm4, (%rdx,%rax,8)       # x2[j..j+3] += ...
        addq    $4, %rax
        cmpq    %rbx, %rax
        jl      .Lvec

.Lreduce:
        vextractf128 $1, %ymm0, %xmm5
        vaddpd  %xmm5, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0        # xmm0[0] = horizontal sum

        cmpq    %rdi, %rax
        jge     .Lrowdone

.Lscalar:
        vmovsd  (%r11,%rax,8), %xmm2
        vmulsd  (%rcx,%rax,8), %xmm2, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        vmulsd  %xmm1, %xmm2, %xmm4
        vaddsd  (%rdx,%rax,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%rdx,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Lscalar

.Lrowdone:
        vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%r10,8)       # x1[i] += dot

        leaq    (%r11,%rdi,8), %r11        # next row
        incq    %r10
        cmpq    %rdi, %r10
        jl      .Louter

        vzeroupper
        popq    %rbx
        ret
        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
