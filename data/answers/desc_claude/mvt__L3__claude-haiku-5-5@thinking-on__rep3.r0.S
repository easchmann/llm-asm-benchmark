# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# For each row i:
#   x1[i] += sum_j A[i][j] * y_1[j]
#   x2[j] += A[i][j] * y_2[i]          for all j
# Both updates are done in one pass over A.

        .text
        .globl  mvt
        .type   mvt, @function

mvt:
        testq   %rdi, %rdi
        jle     .Lret

        movq    %r9, %rax               # rax = current row pointer (A)
        movq    %rdi, %r9
        andq    $-4, %r9                # r9 = n rounded down to a multiple of 4
        xorl    %r10d, %r10d            # i = 0

.Lrow:
        cmpq    %rdi, %r10
        jge     .Lend

        vbroadcastsd (%r8,%r10,8), %ymm1   # t = y_2[i] (all lanes)
        vxorpd  %ymm0, %ymm0, %ymm0        # vector dot-product accumulator
        xorl    %r11d, %r11d               # j = 0

        # ---- vector part: 4 elements per iteration ----
.Lvec:
        cmpq    %r9, %r11
        jge     .Lvecdone
        vmovupd (%rax,%r11,8), %ymm2       # A[i][j..j+3]
        vmulpd  (%rcx,%r11,8), %ymm2, %ymm3   # A * y_1
        vaddpd  %ymm3, %ymm0, %ymm0        # accumulate dot product
        vmulpd  %ymm1, %ymm2, %ymm4        # t * A
        vaddpd  (%rdx,%r11,8), %ymm4, %ymm4   # + x2[j..j+3]
        vmovupd %ymm4, (%rdx,%r11,8)       # store x2
        addq    $4, %r11
        jmp     .Lvec

.Lvecdone:
        # horizontal reduction of ymm0 into xmm0 (low double)
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0

        # ---- scalar tail ----
.Lsc:
        cmpq    %rdi, %r11
        jge     .Lscdone
        vmovsd  (%rax,%r11,8), %xmm2       # A[i][j]
        vmulsd  (%rcx,%r11,8), %xmm2, %xmm3   # A * y_1
        vaddsd  %xmm3, %xmm0, %xmm0
        vmulsd  %xmm1, %xmm2, %xmm4        # t * A
        vaddsd  (%rdx,%r11,8), %xmm4, %xmm4   # + x2[j]
        vmovsd  %xmm4, (%rdx,%r11,8)
        incq    %r11
        jmp     .Lsc

.Lscdone:
        # x1[i] += dot
        vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%r10,8)

        # advance to next row: rax += n*8 bytes
        leaq    (%rax,%rdi,8), %rax
        incq    %r10
        jmp     .Lrow

.Lend:
        vzeroupper

.Lret:
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
