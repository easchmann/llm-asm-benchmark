# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
        .text
        .globl  atax
        .type   atax, @function
atax:
        movq    %rsi, %r10
        andq    $-4, %r10               # r10 = n rounded down to multiple of 4

        # ---- y = 0 ----
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax
.Lzv:
        cmpq    %r10, %rax
        jae     .Lzt
        vmovupd %ymm0, (%r8,%rax,8)
        addq    $4, %rax
        jmp     .Lzv
.Lzt:
        cmpq    %rsi, %rax
        jae     .Lzdone
        vmovsd  %xmm0, (%r8,%rax,8)
        incq    %rax
        jmp     .Lzt
.Lzdone:
        movq    %rdx, %r11              # r11 = current row pointer

.Lrow:
        # ---- t = dot(A[i,:], x) ----
        vxorpd  %ymm1, %ymm1, %ymm1
        xorl    %eax, %eax
.Ldv:
        cmpq    %r10, %rax
        jae     .Ldred
        vmovupd (%r11,%rax,8), %ymm2
        vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        addq    $4, %rax
        jmp     .Ldv
.Ldred:
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
.Ldt:
        cmpq    %rsi, %rax
        jae     .Lddone
        vmovsd  (%r11,%rax,8), %xmm2
        vmulsd  (%rcx,%rax,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        incq    %rax
        jmp     .Ldt
.Lddone:
        vmovsd  %xmm1, (%r9)
        addq    $8, %r9

        # ---- y += t * A[i,:] ----
        vbroadcastsd %xmm1, %ymm3
        xorl    %eax, %eax
.Lav:
        cmpq    %r10, %rax
        jae     .Lat
        vmovupd (%r11,%rax,8), %ymm2
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  (%r8,%rax,8), %ymm2, %ymm2
        vmovupd %ymm2, (%r8,%rax,8)
        addq    $4, %rax
        jmp     .Lav
.Lat:
        cmpq    %rsi, %rax
        jae     .Ladone
        vmovsd  (%r11,%rax,8), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%r8,%rax,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r8,%rax,8)
        incq    %rax
        jmp     .Lat
.Ladone:
        leaq    (%r11,%rsi,8), %r11
        decq    %rdi
        jnz     .Lrow

        vzeroupper
        ret
        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
